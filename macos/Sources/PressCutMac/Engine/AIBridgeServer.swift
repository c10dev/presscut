import AppKit
import Foundation
import Network
import SwiftUI

/// Localhost-only (127.0.0.1) HTTP Bridge allowing AI agents (Antigravity, Claude Code, MCP)
/// to inspect timeline state, edit clips (always recorded to Undo stack), and capture live PNG frames.
final class AIBridgeServer: @unchecked Sendable {
    private let port: UInt16
    private weak var store: EditorStore?
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "presscut.aibridge", qos: .userInitiated)

    init(port: UInt16 = 4199, store: EditorStore) {
        self.port = port
        self.store = store
    }

    func start() {
        do {
            let params = NWParameters.tcp
            params.requiredLocalEndpoint = NWEndpoint.hostPort(
                host: .ipv4(.loopback),
                port: NWEndpoint.Port(rawValue: port)!
            )
            let listener = try NWListener(using: params)
            listener.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            print("[AIBridge] Failed to start on 127.0.0.1:\(port): \(error)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handleConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1_048_576) { [weak self] data, _, _, error in
            guard let self, let data, error == nil,
                  let raw = String(data: data, encoding: .utf8) else {
                conn.cancel()
                return
            }

            Task {
                let response = await self.route(rawRequest: raw)
                conn.send(content: response, completion: .contentProcessed { _ in
                    conn.cancel()
                })
            }
        }
    }

    private func route(rawRequest: String) async -> Data {
        let parts = rawRequest.components(separatedBy: "\r\n\r\n")
        let headerLines = (parts.first ?? "").components(separatedBy: "\r\n")
        let bodyString = parts.count > 1 ? parts.dropFirst().joined(separator: "\r\n\r\n") : ""
        let requestLine = (headerLines.first ?? "").split(separator: " ")
        guard requestLine.count >= 2 else {
            return httpJSON(status: "400 Bad Request", object: ["error": "Malformed HTTP request"])
        }

        let method = String(requestLine[0])
        let fullTarget = String(requestLine[1])
        let targetParts = fullTarget.split(separator: "?", maxSplits: 1)
        let path = String(targetParts[0])
        let query = targetParts.count > 1 ? parseQuery(String(targetParts[1])) : [:]

        guard let store else {
            return httpJSON(status: "503 Service Unavailable", object: ["error": "EditorStore unavailable"])
        }

        switch (method, path) {
        case ("GET", "/health"):
            return httpJSON(status: "200 OK", object: ["ok": true, "app": "PressCutMac", "port": Int(port)])

        case ("GET", "/state"):
            let payload: Data = await MainActor.run {
                struct StateDTO: Encodable {
                    let currentFrame: Int
                    let selectedClipID: String?
                    let canUndo: Bool
                    let canRedo: Bool
                    let project: PressCutProject
                }
                let dto = StateDTO(
                    currentFrame: store.currentFrame,
                    selectedClipID: store.selectedClipID,
                    canUndo: store.canUndo,
                    canRedo: store.canRedo,
                    project: store.project
                )
                return (try? JSONEncoder().encode(dto)) ?? Data("{}".utf8)
            }
            return httpRaw(status: "200 OK", contentType: "application/json; charset=utf-8", body: payload)

        case ("GET", "/capture"):
            let reqFrame = query["frame"].flatMap(Int.init)
            let pngData: Data? = await MainActor.run {
                let targetFrame = reqFrame ?? store.currentFrame
                let w = CGFloat(store.project.width)
                let h = CGFloat(store.project.height)
                let view = PreviewCanvasView(project: store.project, frame: targetFrame, resolveURL: store.resolvePublicURL)
                    .frame(width: w, height: h)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 0.5 // Crisp 540x960 preview for fast AI visual inspection
                guard let cg = renderer.cgImage else { return nil }
                let rep = NSBitmapImageRep(cgImage: cg)
                return rep.representation(using: .png, properties: [:])
            }
            guard let pngData else {
                return httpJSON(status: "500 Internal Server Error", object: ["error": "Failed to capture frame"])
            }
            return httpRaw(status: "200 OK", contentType: "image/png", body: pngData)

        case ("POST", "/seek"):
            guard let json = parseJSON(bodyString), let frame = json["frame"] as? Int else {
                return httpJSON(status: "400 Bad Request", object: ["error": "Missing integer 'frame'"])
            }
            await MainActor.run { store.seek(to: frame) }
            return httpJSON(status: "200 OK", object: ["ok": true, "frame": frame])

        case ("POST", "/split"):
            let frameOpt = parseJSON(bodyString)?["frame"] as? Int
            await MainActor.run {
                if let f = frameOpt { store.seek(to: f) }
                store.splitAtPlayhead()
            }
            return httpJSON(status: "200 OK", object: ["ok": true])

        case ("POST", "/clip/update"):
            guard let json = parseJSON(bodyString), let clipID = json["id"] as? String else {
                return httpJSON(status: "400 Bad Request", object: ["error": "Missing clip 'id'"])
            }
            let updated: Bool = await MainActor.run {
                store.applyAIEdit(clipID: clipID, patch: json)
            }
            return updated
                ? httpJSON(status: "200 OK", object: ["ok": true, "id": clipID])
                : httpJSON(status: "404 Not Found", object: ["error": "Clip not found"])

        case ("POST", "/clip/add"):
            let newID: String = await MainActor.run {
                store.addClip()
                return store.selectedClipID ?? ""
            }
            return httpJSON(status: "200 OK", object: ["ok": true, "id": newID])

        case ("POST", "/clip/delete"):
            guard let json = parseJSON(bodyString), let clipID = json["id"] as? String else {
                return httpJSON(status: "400 Bad Request", object: ["error": "Missing clip 'id'"])
            }
            await MainActor.run {
                store.selectedClipID = clipID
                store.deleteSelectedClip()
            }
            return httpJSON(status: "200 OK", object: ["ok": true])

        case ("POST", "/undo"):
            await MainActor.run { store.undo() }
            return httpJSON(status: "200 OK", object: ["ok": true])

        case ("POST", "/redo"):
            await MainActor.run { store.redo() }
            return httpJSON(status: "200 OK", object: ["ok": true])

        case ("POST", "/import/obsidian"):
            guard let json = parseJSON(bodyString), let notePath = json["path"] as? String else {
                return httpJSON(status: "400 Bad Request", object: ["error": "Missing 'path' to Obsidian .md note"])
            }
            let ok: Bool = await MainActor.run {
                store.importObsidianNote(at: URL(fileURLWithPath: notePath))
            }
            return ok
                ? httpJSON(status: "200 OK", object: ["ok": true, "path": notePath])
                : httpJSON(status: "500 Internal Server Error", object: ["error": "Failed to import Obsidian note"])

        case ("POST", "/save"):
            await MainActor.run { store.saveProject() }
            return httpJSON(status: "200 OK", object: ["ok": true])

        default:
            return httpJSON(status: "404 Not Found", object: ["error": "Unknown endpoint \(method) \(path)"])
        }
    }

    private func parseQuery(_ q: String) -> [String: String] {
        var result: [String: String] = [:]
        for pair in q.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 {
                result[String(kv[0])] = String(kv[1])
            }
        }
        return result
    }

    private func parseJSON(_ body: String) -> [String: Any]? {
        guard let data = body.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func httpJSON(status: String, object: [String: Any]) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        return httpRaw(status: status, contentType: "application/json; charset=utf-8", body: body)
    }

    private func httpRaw(status: String, contentType: String, body: Data) -> Data {
        let headers = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var out = Data(headers.utf8)
        out.append(body)
        return out
    }
}
