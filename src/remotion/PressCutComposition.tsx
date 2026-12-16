import React from "react";
import { AbsoluteFill, Audio, Img, OffthreadVideo, Sequence, interpolate, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { CinematicSubtitle, Hairline } from "../design/primitives";
import { COLORS, LAYOUT, TYPE } from "../design/tokens";
import { SCENE_REGISTRY } from "../scenes/registry";
import { BrollConfig, PressCutProject } from "../types/project";

const resolveAsset = (src: string, isBrowserPlayer: boolean): string => {
  if (/^https?:\/\//i.test(src) || src.startsWith("/")) return src;
  return isBrowserPlayer ? `/${src}` : staticFile(src);
};

const MediaSurface: React.FC<{
  src: string;
  startFrom?: number;
  localFrame: number;
  durationInFrames: number;
  fps: number;
  filter: string;
  isBrowserPlayer: boolean;
}> = ({ src, startFrom = 0, localFrame, durationInFrames, fps, filter, isBrowserPlayer }) => {
  const resolved = resolveAsset(src, isBrowserPlayer);
  const isVideo = /\.(mp4|mov|webm)$/i.test(src);
  const scale = interpolate(localFrame, [0, Math.max(1, durationInFrames)], [1.03, 1.11], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  if (isVideo) {
    return (
      <OffthreadVideo
        src={resolved}
        muted
        startFrom={Math.round(startFrom * fps)}
        style={{ width: "100%", height: "100%", objectFit: "cover", filter, transform: `scale(${scale})` }}
      />
    );
  }
  return <Img src={resolved} style={{ width: "100%", height: "100%", objectFit: "cover", filter, transform: `scale(${scale})` }} />;
};

const BrollLayer: React.FC<{
  broll?: BrollConfig;
  localFrame: number;
  durationInFrames: number;
  fps: number;
  fullBleed: boolean;
  isBrowserPlayer: boolean;
  isLongform: boolean;
}> = ({ broll, localFrame, durationInFrames, fps, fullBleed, isBrowserPlayer, isLongform }) => {
  if (!broll) return null;

  const mediaFilter = fullBleed
    ? "contrast(1.06) saturate(0.92) brightness(0.92)"
    : "grayscale(55%) contrast(1.12) brightness(0.65)";

  const scrimGradient = fullBleed
    ? "linear-gradient(180deg, rgba(11,12,14,0.78) 0%, rgba(11,12,14,0.12) 28%, rgba(11,12,14,0.18) 68%, rgba(11,12,14,0.92) 92%, rgba(11,12,14,0.98) 100%)"
    : "linear-gradient(180deg, rgba(11,12,14,0.88) 0%, rgba(11,12,14,0.62) 44%, rgba(11,12,14,0.94) 88%, rgba(11,12,14,0.98) 100%)";

  if ((broll.layout === "split" || broll.layout === "triptych") && broll.items && broll.items.length > 0) {
    return (
      <AbsoluteFill style={{ backgroundColor: COLORS.ink, overflow: "hidden" }}>
        <div
          style={{
            position: "absolute",
            top: isLongform ? 170 : 255,
            bottom: isLongform ? 160 : 340,
            left: LAYOUT.marginX,
            right: LAYOUT.marginX,
            display: "flex",
            flexDirection: isLongform ? "row" : "column",
            gap: 10,
          }}
        >
          {broll.items.map((item, idx) => {
            const delay = idx * 10;
            const op = interpolate(localFrame, [delay, delay + 10], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
            const ty = interpolate(localFrame, [delay, delay + 12], [16, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
            return (
              <div
                key={item.src + idx}
                style={{
                  flex: 1,
                  position: "relative",
                  overflow: "hidden",
                  opacity: op,
                  transform: `translateY(${ty}px)`,
                  borderTop: "1px solid rgba(243,239,230,0.22)",
                }}
              >
                <MediaSurface
                  src={item.src}
                  startFrom={item.startFrom}
                  localFrame={Math.max(0, localFrame - delay)}
                  durationInFrames={durationInFrames}
                  fps={fps}
                  filter="contrast(1.06) saturate(0.9) brightness(0.9)"
                  isBrowserPlayer={isBrowserPlayer}
                />
                {item.label && (
                  <div
                    style={{
                      position: "absolute",
                      bottom: 14,
                      left: 18,
                      ...TYPE.micro,
                      fontSize: 17,
                      color: COLORS.paper,
                      textShadow: "0 2px 10px rgba(0,0,0,0.95)",
                    }}
                  >
                    {item.label}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      </AbsoluteFill>
    );
  }

  if (broll.cuts && broll.cuts.length > 0) {
    const cutLen = Math.max(1, durationInFrames / broll.cuts.length);
    const cutIdx = Math.min(broll.cuts.length - 1, Math.floor(localFrame / cutLen));
    const currentCut = broll.cuts[cutIdx];
    const cutLocalFrame = Math.max(0, localFrame - cutIdx * cutLen);
    const fadeIn = interpolate(cutLocalFrame, [0, 5], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
    return (
      <AbsoluteFill style={{ opacity: fadeIn, overflow: "hidden" }}>
        <MediaSurface
          src={currentCut.src}
          startFrom={currentCut.startFrom}
          localFrame={cutLocalFrame}
          durationInFrames={cutLen}
          fps={fps}
          filter={mediaFilter}
          isBrowserPlayer={isBrowserPlayer}
        />
        <AbsoluteFill style={{ background: scrimGradient }} />
      </AbsoluteFill>
    );
  }

  if (!broll.src) return null;
  const fadeIn = interpolate(localFrame, [0, 8], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <AbsoluteFill style={{ opacity: fadeIn, overflow: "hidden" }}>
      <MediaSurface
        src={broll.src}
        startFrom={broll.startFrom}
        localFrame={localFrame}
        durationInFrames={durationInFrames}
        fps={fps}
        filter={mediaFilter}
        isBrowserPlayer={isBrowserPlayer}
      />
      <AbsoluteFill style={{ background: scrimGradient }} />
    </AbsoluteFill>
  );
};

export const PressCutComposition: React.FC<{
  project: PressCutProject;
  isBrowserPlayer?: boolean;
}> = ({ project, isBrowserPlayer = false }) => {
  const frame = useCurrentFrame();
  const { durationInFrames, fps, width, height } = useVideoConfig();
  const isLongform = width > height;

  if (!project.clips || project.clips.length === 0) {
    return (
      <AbsoluteFill style={{ backgroundColor: COLORS.ink, color: COLORS.paper, alignItems: "center", justifyContent: "center" }}>
        <div style={{ ...TYPE.masthead }}>No clips in project</div>
      </AbsoluteFill>
    );
  }

  let clipIdx = 0;
  for (let i = 0; i < project.clips.length; i++) {
    if (frame >= project.clips[i].startFrame) clipIdx = i;
  }
  const activeClip = project.clips[clipIdx];
  const localFrame = Math.max(0, frame - activeClip.startFrame);
  const showSubtitle = frame >= activeClip.startFrame && frame < activeClip.startFrame + activeClip.durationInFrames + activeClip.gapAfterFrames;
  const isFullBleed = activeClip.mode === "full_broll";
  const progressPct = Math.min(100, (frame / Math.max(1, durationInFrames - 1)) * 100);
  const counterText = `${String(clipIdx + 1).padStart(2, "0")} / ${String(project.clips.length).padStart(2, "0")}`;

  const SceneComp = (SCENE_REGISTRY[activeClip.sceneType] ?? SCENE_REGISTRY.headline_card).component;

  return (
    <AbsoluteFill style={{ backgroundColor: COLORS.ink, color: COLORS.paper }}>
      <BrollLayer
        broll={activeClip.broll}
        localFrame={localFrame}
        durationInFrames={activeClip.durationInFrames}
        fps={fps}
        fullBleed={isFullBleed}
        isBrowserPlayer={isBrowserPlayer}
        isLongform={isLongform}
      />

      {project.clips.map((clip) =>
        clip.audio ? (
          <Sequence key={clip.id} from={clip.startFrame} durationInFrames={clip.durationInFrames}>
            <Audio src={resolveAsset(clip.audio, isBrowserPlayer)} />
          </Sequence>
        ) : null
      )}

      {/* Editorial Masthead */}
      <div
        style={{
          position: "absolute",
          top: isLongform ? 44 : LAYOUT.topSafe,
          left: LAYOUT.marginX,
          right: LAYOUT.marginX,
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 12 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
            <span style={{ ...TYPE.micro, color: COLORS.vermilion }}>{counterText}</span>
            <span style={{ ...TYPE.micro, color: COLORS.paperDim }}>{activeClip.kicker}</span>
          </div>
          {project.brandSymbol && (
            <Img src={resolveAsset(project.brandSymbol, isBrowserPlayer)} style={{ width: 48, height: 48, opacity: 0.85 }} />
          )}
        </div>
        <Hairline color={COLORS.hairlineStrong} />
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", marginTop: 14 }}>
          <div style={{ ...TYPE.masthead, fontSize: isLongform ? 28 : 34, color: COLORS.paper }}>{project.title}</div>
          {activeClip.broll?.credit && (
            <div style={{ ...TYPE.micro, fontSize: 15, color: COLORS.paperFaint }}>{activeClip.broll.credit}</div>
          )}
        </div>
      </div>

      {/* Scene Overlay Stage */}
      {!isFullBleed && (
        <div
          style={{
            position: "absolute",
            top: isLongform ? 150 : 290,
            bottom: isLongform ? 170 : 430,
            left: 0,
            right: 0,
          }}
        >
          <SceneComp localFrame={localFrame} clip={activeClip} />
        </div>
      )}

      {/* Borderless Broadcast Subtitle */}
      {showSubtitle && activeClip.text && (
        <CinematicSubtitle
          text={activeClip.text}
          customChunks={activeClip.chunks}
          localFrame={localFrame}
          durationInFrames={activeClip.durationInFrames}
          isLongform={isLongform}
        />
      )}

      {/* Editorial Progress Bar */}
      <div style={{ position: "absolute", bottom: 0, left: 0, right: 0, height: 4, backgroundColor: COLORS.hairline }}>
        <div style={{ width: `${progressPct}%`, height: "100%", backgroundColor: COLORS.vermilion }} />
      </div>
    </AbsoluteFill>
  );
};
