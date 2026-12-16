import AppKit
import SwiftUI

struct PreviewCanvasView: View {
    let project: PressCutProject
    let frame: Int
    let resolveURL: (String?) -> URL?

    var body: some View {
        let isLongform = project.width > project.height
        GeometryReader { geo in
            let scaleX = geo.size.width / CGFloat(project.width)
            let scaleY = geo.size.height / CGFloat(project.height)
            let scale = min(scaleX, scaleY)

            ZStack {
                Color.pcInk
                if let (idx, clip) = project.activeClip(at: frame) {
                    let localFrame = max(0, frame - clip.startFrame)
                    let isFullBleed = clip.mode == "full_broll"

                    // 1. B-roll Layer (Single / Cuts / Triptych)
                    brollView(clip: clip, localFrame: localFrame, isFullBleed: isFullBleed, isLongform: isLongform)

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

                    // 3. Swiss Editorial Overlay Stage (when overlay mode)
                    if !isFullBleed {
                        sceneOverlay(clip: clip, localFrame: localFrame)
                            .padding(.horizontal, 72)
                            .padding(.top, isLongform ? 150 : 290)
                            .padding(.bottom, isLongform ? 160 : 420)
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
                            .padding(.bottom, isLongform ? 76 : 230)
                        }
                    }

                    // 5. Bottom Editorial Progress Bar
                    VStack {
                        Spacer()
                        GeometryReader { barGeo in
                            let pct = min(1.0, Double(frame) / Double(max(1, project.totalFrames - 1)))
                            ZStack(alignment: .leading) {
                                Color.pcPaper.opacity(0.18)
                                Color.pcVermilion.frame(width: barGeo.size.width * pct)
                            }
                        }
                        .frame(height: 4)
                    }
                }
            }
            .frame(width: CGFloat(project.width), height: CGFloat(project.height))
            .scaleEffect(scale)
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func brollView(clip: CutClip, localFrame: Int, isFullBleed: Bool, isLongform: Bool) -> some View {
        if let broll = clip.broll {
            if (broll.layout == "triptych" || broll.layout == "split"), let items = broll.items, !items.isEmpty {
                let stack: AnyLayout = isLongform ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
                stack {
                    ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                        ZStack(alignment: .bottomLeading) {
                            imageView(src: item.src, localFrame: max(0, localFrame - idx * 8), duration: clip.durationInFrames)
                            if let lbl = item.label {
                                Text(lbl.uppercased())
                                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color.pcPaper)
                                    .shadow(color: .black, radius: 6, y: 2)
                                    .padding(14)
                            }
                        }
                        .clipped()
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
                        imageView(src: src, localFrame: localFrame, duration: clip.durationInFrames)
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
    private func imageView(src: String, localFrame: Int, duration: Int) -> some View {
        if let url = resolveURL(src),
           let nsImage = MediaCache.shared.mediaImage(for: url, localFrame: localFrame, fps: project.fps) {
            let zoom = 1.03 + 0.08 * min(1.0, Double(localFrame) / Double(max(1, duration)))
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFill()
                .scaleEffect(zoom)
        } else {
            Color.pcInk
        }
    }

    @ViewBuilder
    private func sceneOverlay(clip: CutClip, localFrame: Int) -> some View {
        switch clip.sceneType {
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
