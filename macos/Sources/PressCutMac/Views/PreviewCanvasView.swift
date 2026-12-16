import AppKit
import SwiftUI

struct PreviewCanvasView: View {
    let project: PressCutProject
    let frame: Int
    let resolveURL: (String?) -> URL?

    var body: some View {
        let canvasW = CGFloat(project.width)
        let canvasH = CGFloat(project.height)

        GeometryReader { geo in
            let scale = min(geo.size.width / canvasW, geo.size.height / canvasH)
            let fittedW = canvasW * scale
            let fittedH = canvasH * scale

            ZStack {
                canvasContent(canvasW: canvasW, canvasH: canvasH)
                    .frame(width: canvasW, height: canvasH)
                    .clipped()
                    .scaleEffect(scale)
                    .frame(width: fittedW, height: fittedH)
                    .clipped()
                    .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    .shadow(color: .black.opacity(0.65), radius: 24, y: 8)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    @ViewBuilder
    private func canvasContent(canvasW: CGFloat, canvasH: CGFloat) -> some View {
        let isLongform = project.width > project.height

        ZStack {
            Color.pcInk

            if let (idx, clip) = project.activeClip(at: frame) {
                let localFrame = max(0, frame - clip.startFrame)
                let isFullBleed = clip.mode == "full_broll"

                // 1. B-roll Layer (strictly bounded to canvasW x canvasH so landscape images never push ZStack width!)
                brollView(clip: clip, localFrame: localFrame, isFullBleed: isFullBleed, isLongform: isLongform, canvasW: canvasW, canvasH: canvasH)
                    .frame(width: canvasW, height: canvasH)
                    .clipped()

                // 2. Editorial Masthead
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 14) {
                            Text(String(format: "%02d / %02d", idx + 1, project.clips.count))
                                .font(.system(size: 19, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.pcVermilion)
                            Text(clip.kicker.uppercased())
                                .font(.system(size: 19, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.pcPaper.opacity(0.62))
                        }
                        Spacer()
                    }
                    Rectangle()
                        .fill(Color.pcPaper.opacity(0.42))
                        .frame(height: 1)
                    HStack(alignment: .firstTextBaseline) {
                        Text(project.title)
                            .font(.system(size: isLongform ? 28 : 34, weight: .bold, design: .serif))
                            .foregroundStyle(Color.pcPaper)
                        Spacer()
                        if let credit = clip.broll?.credit, !credit.isEmpty {
                            Text(credit.uppercased())
                                .font(.system(size: 15, weight: .medium, design: .monospaced))
                                .foregroundStyle(Color.pcPaper.opacity(0.38))
                        }
                    }
                    Spacer()
                }
                .padding(.top, isLongform ? 44 : 96)
                .padding(.horizontal, 72)
                .frame(width: canvasW, height: canvasH)

                // 3. Swiss Editorial Overlay Stage (when overlay mode)
                if !isFullBleed {
                    sceneOverlay(clip: clip, localFrame: localFrame)
                        .padding(.horizontal, 72)
                        .padding(.top, isLongform ? 150 : 280)
                        .padding(.bottom, isLongform ? 160 : 410)
                        .frame(width: canvasW, height: canvasH)
                }

                // 4. Borderless Broadcast Subtitle
                if let activeChunk = currentSubtitleChunk(clip: clip, localFrame: localFrame) {
                    VStack {
                        Spacer()
                        HStack {
                            Text(activeChunk)
                                .font(.system(size: isLongform ? 44 : 48, weight: .bold))
                                .foregroundStyle(Color.pcPaper)
                                .shadow(color: .black.opacity(0.95), radius: 14, x: 0, y: 4)
                                .multilineTextAlignment(isLongform ? .center : .leading)
                            if !isLongform { Spacer() }
                        }
                        .padding(.horizontal, 72)
                        .padding(.trailing, isLongform ? 0 : 64)
                        .padding(.bottom, isLongform ? 76 : 225)
                    }
                    .frame(width: canvasW, height: canvasH)
                }

                // 5. Bottom Editorial Progress Bar
                VStack {
                    Spacer()
                    let pct = min(1.0, Double(frame) / Double(max(1, project.totalFrames - 1)))
                    ZStack(alignment: .leading) {
                        Color.pcPaper.opacity(0.18)
                        Color.pcVermilion.frame(width: canvasW * pct)
                    }
                    .frame(width: canvasW, height: 4)
                }
                .frame(width: canvasW, height: canvasH)
            }
        }
    }

    @ViewBuilder
    private func brollView(clip: CutClip, localFrame: Int, isFullBleed: Bool, isLongform: Bool, canvasW: CGFloat, canvasH: CGFloat) -> some View {
        if let broll = clip.broll {
            if (broll.layout == "triptych" || broll.layout == "split"), let items = broll.items, !items.isEmpty {
                let stack: AnyLayout = isLongform ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
                stack {
                    ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                        GeometryReader { panelGeo in
                            ZStack(alignment: .bottomLeading) {
                                imageView(
                                    src: item.src,
                                    localFrame: max(0, localFrame - idx * 8),
                                    duration: clip.durationInFrames,
                                    width: panelGeo.size.width,
                                    height: panelGeo.size.height
                                )
                                if let lbl = item.label {
                                    Text(lbl.uppercased())
                                        .font(.system(size: 17, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Color.pcPaper)
                                        .shadow(color: .black, radius: 6, y: 2)
                                        .padding(14)
                                }
                            }
                            .frame(width: panelGeo.size.width, height: panelGeo.size.height)
                            .clipped()
                        }
                    }
                }
                .padding(.horizontal, 72)
                .padding(.top, isLongform ? 160 : 255)
                .padding(.bottom, isLongform ? 150 : 340)
            } else {
                let activeSrc: String? = {
                    if let cuts = broll.cuts, !cuts.isEmpty {
                        let cutLen = max(1.0, Double(clip.durationInFrames) / Double(cuts.count))
                        let cutIdx = min(cuts.count - 1, Int(Double(localFrame) / cutLen))
                        return cuts[cutIdx].src
                    }
                    return broll.src
                }()
                if let src = activeSrc {
                    ZStack {
                        imageView(src: src, localFrame: localFrame, duration: clip.durationInFrames, width: canvasW, height: canvasH)
                            .saturation(isFullBleed ? 0.92 : 0.45)
                            .brightness(isFullBleed ? -0.05 : -0.22)
                        LinearGradient(
                            colors: isFullBleed
                                ? [Color.pcInk.opacity(0.75), Color.pcInk.opacity(0.14), Color.pcInk.opacity(0.2), Color.pcInk.opacity(0.95)]
                                : [Color.pcInk.opacity(0.88), Color.pcInk.opacity(0.62), Color.pcInk.opacity(0.95)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func imageView(src: String, localFrame: Int, duration: Int, width: CGFloat, height: CGFloat) -> some View {
        if let url = resolveURL(src),
           let nsImage = MediaCache.shared.mediaImage(for: url, localFrame: localFrame, fps: project.fps) {
            let zoom = 1.03 + 0.08 * min(1.0, Double(localFrame) / Double(max(1, duration)))
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .scaleEffect(zoom)
                .frame(width: width, height: height)
                .clipped()
        } else {
            Color.pcInk.frame(width: width, height: height)
        }
    }

    @ViewBuilder
    private func sceneOverlay(clip: CutClip, localFrame: Int) -> some View {
        switch clip.sceneType {
        case "radar_blackout":
            let sweepDeg = Double(localFrame) * 3.4
            VStack(spacing: 42) {
                Spacer()
                ZStack {
                    Circle().stroke(Color.pcPaper.opacity(0.14), lineWidth: 1).frame(width: 120, height: 120)
                    Circle().stroke(Color.pcPaper.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 5])).frame(width: 230, height: 230)
                    Circle().stroke(Color.pcPaper.opacity(0.34), lineWidth: 1).frame(width: 340, height: 340)
                    Rectangle().fill(Color.pcPaper.opacity(0.12)).frame(width: 1, height: 360)
                    Rectangle().fill(Color.pcPaper.opacity(0.12)).frame(width: 360, height: 1)
                    Rectangle()
                        .fill(Color.pcVermilion)
                        .frame(width: 2, height: 170)
                        .offset(y: -85)
                        .rotationEffect(.degrees(sweepDeg))
                    Circle().fill(Color.pcVermilion).frame(width: 8, height: 8).offset(x: -60, y: -64)
                    Circle().fill(Color.pcVermilion).frame(width: 8, height: 8).offset(x: 74, y: -32)
                    Circle().fill(Color.pcVermilion).frame(width: 8, height: 8).offset(x: -28, y: 76)
                    Circle().fill(Color.pcPaper).frame(width: 8, height: 8)
                }
                VStack(spacing: 0) {
                    Rectangle().fill(Color.pcPaper.opacity(0.42)).frame(height: 1)
                    swissDataRow("01", "GPS / GNSS", "SIGNAL LOST", .pcVermilion)
                    swissDataRow("02", "FINANCIAL SYNC", "OFFLINE", .pcVermilion)
                    swissDataRow("03", "MILITARY RADAR", "BLIND", .pcVermilion)
                }
                Spacer()
            }
        case "coldwar_vs_leo":
            VStack(alignment: .leading, spacing: 36) {
                Spacer()
                VStack(alignment: .leading, spacing: 10) {
                    Rectangle().fill(Color.pcPaper.opacity(0.42)).frame(height: 1)
                    Text("ERA 01 · 1957—1969")
                        .font(.system(size: 19, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.pcPaper.opacity(0.62))
                        .padding(.top, 16)
                    Text("체제 과시 · 달 착륙")
                        .font(.system(size: 50, weight: .black, design: .serif))
                        .foregroundStyle(Color.pcPaper)
                    Text("국가 주도 · 소수 대형 정지궤도 위성")
                        .font(.system(size: 26))
                        .foregroundStyle(Color.pcPaper.opacity(0.65))
                }
                HStack(spacing: 16) {
                    Rectangle().fill(Color.pcSteel.opacity(0.45)).frame(height: 1)
                    Text("1991 GULF WAR · INFLECTION")
                        .font(.system(size: 17, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.pcSteel)
                    Rectangle().fill(Color.pcSteel.opacity(0.45)).frame(height: 1)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("ERA 02 · 2026 PROLIFERATED LEO")
                        .font(.system(size: 19, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.pcSteel)
                    Text("민간 위성 = 군사 인프라")
                        .font(.system(size: 50, weight: .black, design: .serif))
                        .foregroundStyle(Color.pcPaper)
                    Text("작동 위성 15,700+ · 전장 통신 · 드론 지휘")
                        .font(.system(size: 26))
                        .foregroundStyle(Color.pcPaper)
                    Rectangle().fill(Color.pcSteel).frame(height: 2).padding(.top, 14)
                }
                Spacer()
            }
        case "three_powers":
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Rectangle().fill(Color.pcPaper.opacity(0.42)).frame(height: 1)
                dossierRow("01 / USA", "‘골든 돔’ 우주 요격 위성", "미사일 방어 구상 — 위성·발사체 파괴에도 전용 가능", .pcSteel)
                dossierRow("02 / CHN", "위성 요격 시험 · 메가 위성군", "2007 지상 ASAT · 궈왕(1.3만) + 첸판(1.5만) 구축", .pcAmber)
                dossierRow("03 / RUS", "우주 기반 핵 EMP 무기 우려", "1967 우주조약 정면 위반 · 저궤도 인프라 대량 마비", .pcVermilion)
                Spacer()
            }
        case "debris_counter":
            let pct = min(1.0, Double(localFrame) / 80.0)
            let count = Int(1_500_000.0 * pct)
            VStack(alignment: .leading, spacing: 18) {
                Spacer()
                Rectangle().fill(Color.pcPaper.opacity(0.42)).frame(height: 1)
                Text("ESA MASTER MODEL · 1—10CM DEBRIS")
                    .font(.system(size: 19, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.pcAmber)
                Text(count.formatted(.number.grouping(.automatic)))
                    .font(.system(size: 104, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.pcPaper)
                Text("부수면 모두가 공멸 — 케슬러 신드롬")
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .foregroundStyle(Color.pcVermilion)
                Spacer()
            }
        case "editorial_quote":
            VStack(alignment: .leading, spacing: 26) {
                Spacer()
                Text(clip.kicker.uppercased())
                    .font(.system(size: 19, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.pcVermilion)
                Rectangle().fill(Color.pcPaper.opacity(0.42)).frame(height: 1)
                VStack(alignment: .leading, spacing: 10) {
                    Text("“지구가 평화롭지 않은 한,")
                        .font(.system(size: 54, weight: .black, design: .serif))
                        .foregroundStyle(Color.pcPaper.opacity(0.65))
                    Text("우주도 평화롭지 않을 것이다.”")
                        .font(.system(size: 54, weight: .black, design: .serif))
                        .foregroundStyle(Color.pcPaper)
                }
                Rectangle().fill(Color.pcPaper.opacity(0.18)).frame(height: 1)
                Text("JAMMING · CYBER · INSPECTOR SATELLITES")
                    .font(.system(size: 20, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.pcPaper.opacity(0.6))
                Spacer()
            }
        default:
            VStack(alignment: .leading, spacing: 24) {
                Spacer()
                Text(clip.kicker.uppercased())
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(hex: clip.accent))
                Rectangle().fill(Color.pcPaper.opacity(0.42)).frame(height: 1)
                Text(clip.headline)
                    .font(.system(size: 58, weight: .black, design: .serif))
                    .foregroundStyle(Color.pcPaper)
                Rectangle().fill(Color.pcPaper.opacity(0.18)).frame(height: 1)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private func swissDataRow(_ idx: String, _ label: String, _ value: String, _ valueColor: Color) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 20) {
                    Text(idx)
                        .font(.system(size: 19, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.pcPaper.opacity(0.36))
                    Text(label)
                        .font(.system(size: 27, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.pcPaper)
                }
                Spacer()
                Text(value)
                    .font(.system(size: 25, weight: .bold, design: .monospaced))
                    .foregroundStyle(valueColor)
            }
            .padding(.vertical, 22)
            Rectangle().fill(Color.pcPaper.opacity(0.18)).frame(height: 1)
        }
    }

    @ViewBuilder
    private func dossierRow(_ code: String, _ title: String, _ desc: String, _ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(code)
                .font(.system(size: 19, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent)
            Text(title)
                .font(.system(size: 42, weight: .black, design: .serif))
                .foregroundStyle(Color.pcPaper)
            Text(desc)
                .font(.system(size: 24))
                .foregroundStyle(Color.pcPaper.opacity(0.65))
        }
        .padding(.vertical, 28)
        Rectangle().fill(Color.pcPaper.opacity(0.18)).frame(height: 1)
    }

    private func currentSubtitleChunk(clip: CutClip, localFrame: Int) -> String? {
        guard localFrame < clip.durationInFrames + clip.gapAfterFrames else { return nil }
        let chunks = clip.chunks.isEmpty ? [clip.text] : clip.chunks
        guard !chunks.isEmpty else { return nil }
        let totalWeight = chunks.reduce(0) { $0 + max(4, $1.count) }
        let progress = min(0.999, max(0.0, Double(localFrame) / Double(max(1, clip.durationInFrames))))
        var acc = 0.0
        for chunk in chunks {
            let w = Double(max(4, chunk.count)) / Double(max(1, totalWeight))
            if progress < acc + w {
                return chunk
            }
            acc += w
        }
        return chunks.last
    }
}
