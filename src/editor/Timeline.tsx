import React from "react";
import { ArrowLeft, ArrowRight, Copy, Plus, Trash2 } from "lucide-react";
import { CutClip, PressCutProject, formatTimecode } from "../types/project";

interface TimelineProps {
  project: PressCutProject;
  currentFrame: number;
  selectedClipId: string | null;
  onSelectClip: (clipId: string) => void;
  onSeek: (frame: number) => void;
  onAddClip: () => void;
  onDuplicateClip: (clipId: string) => void;
  onDeleteClip: (clipId: string) => void;
  onMoveClip: (clipId: string, dir: -1 | 1) => void;
}

const PX_PER_FRAME = 1.6;

export const Timeline: React.FC<TimelineProps> = ({
  project,
  currentFrame,
  selectedClipId,
  onSelectClip,
  onSeek,
  onAddClip,
  onDuplicateClip,
  onDeleteClip,
  onMoveClip,
}) => {
  const totalWidth = Math.max(900, project.totalFrames * PX_PER_FRAME + 80);

  const handleRulerClick = (e: React.MouseEvent<HTMLDivElement>) => {
    const rect = e.currentTarget.getBoundingClientRect();
    const x = e.clientX - rect.left;
    const targetFrame = Math.max(0, Math.min(project.totalFrames - 1, Math.round(x / PX_PER_FRAME)));
    onSeek(targetFrame);
  };

  const selectedIdx = project.clips.findIndex((c) => c.id === selectedClipId);

  return (
    <div style={{ height: 245, backgroundColor: "#0D0F13", borderTop: "1px solid #22262E", display: "flex", flexDirection: "column" }}>
      {/* Timeline Action Bar */}
      <div
        style={{
          height: 40,
          padding: "0 16px",
          borderBottom: "1px solid #1C2028",
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          fontSize: 12,
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
          <span style={{ fontFamily: "ui-monospace, monospace", color: "#D9383A", fontWeight: 700, fontSize: 13 }}>
            {formatTimecode(currentFrame, project.fps)}
          </span>
          <span style={{ color: "#7B8290", fontFamily: "ui-monospace, monospace" }}>
            / {formatTimecode(project.totalFrames, project.fps)} ({project.clips.length} cuts)
          </span>
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
          <button onClick={onAddClip} style={btnStyle("#1B202A", "#F3EFE6")}>
            <Plus size={14} /> Add Cut
          </button>
          {selectedClipId && (
            <>
              <button onClick={() => onMoveClip(selectedClipId, -1)} disabled={selectedIdx <= 0} style={btnStyle("#161A22", "#C7CCD6")}>
                <ArrowLeft size={14} />
              </button>
              <button
                onClick={() => onMoveClip(selectedClipId, 1)}
                disabled={selectedIdx >= project.clips.length - 1}
                style={btnStyle("#161A22", "#C7CCD6")}
              >
                <ArrowRight size={14} />
              </button>
              <button onClick={() => onDuplicateClip(selectedClipId)} style={btnStyle("#161A22", "#C7CCD6")}>
                <Copy size={13} /> Duplicate
              </button>
              <button
                onClick={() => onDeleteClip(selectedClipId)}
                disabled={project.clips.length <= 1}
                style={btnStyle("#2A1417", "#F28B8C")}
              >
                <Trash2 size={13} /> Delete
              </button>
            </>
          )}
        </div>
      </div>

      {/* Scrollable Tracks Area */}
      <div style={{ flex: 1, overflowX: "auto", overflowY: "hidden", position: "relative", padding: "0 20px" }}>
        <div style={{ width: totalWidth, height: "100%", position: "relative" }}>
          {/* Time Ruler */}
          <div
            onClick={handleRulerClick}
            style={{
              height: 28,
              borderBottom: "1px solid #1F242D",
              position: "relative",
              cursor: "pointer",
              userSelect: "none",
            }}
          >
            {Array.from({ length: Math.ceil(project.totalFrames / (project.fps * 5)) + 1 }, (_, i) => {
              const sec = i * 5;
              const left = sec * project.fps * PX_PER_FRAME;
              return (
                <div
                  key={sec}
                  style={{
                    position: "absolute",
                    left,
                    top: 6,
                    fontSize: 10,
                    fontFamily: "ui-monospace, monospace",
                    color: "#6E7582",
                    borderLeft: "1px solid #2A303C",
                    paddingLeft: 4,
                  }}
                >
                  {sec}s
                </div>
              );
            })}
          </div>

          {/* Track 1: Visual / B-roll Cuts */}
          <div style={{ marginTop: 14, position: "relative", height: 64 }}>
            <div style={trackLabelStyle}>VIDEO / B-ROLL</div>
            {project.clips.map((clip: CutClip, idx: number) => {
              const isSelected = clip.id === selectedClipId;
              const left = clip.startFrame * PX_PER_FRAME;
              const width = Math.max(44, clip.durationInFrames * PX_PER_FRAME);
              const isTriptych = clip.broll?.layout === "triptych" || clip.broll?.layout === "split";
              const bg = clip.mode === "full_broll" ? (isTriptych ? "#242B1E" : "#182430") : "#1B1E26";
              const border = isSelected ? "#D9383A" : clip.mode === "full_broll" ? "#3A5A78" : "#2D3340";

              return (
                <div
                  key={clip.id}
                  onClick={() => {
                    onSelectClip(clip.id);
                    onSeek(clip.startFrame);
                  }}
                  style={{
                    position: "absolute",
                    left,
                    top: 18,
                    width,
                    height: 46,
                    backgroundColor: bg,
                    border: `1.5px solid ${border}`,
                    padding: "4px 8px",
                    cursor: "pointer",
                    overflow: "hidden",
                    display: "flex",
                    flexDirection: "column",
                    justifyContent: "space-between",
                  }}
                >
                  <div style={{ display: "flex", justifyContent: "space-between", fontSize: 10, fontFamily: "ui-monospace, monospace", color: "#9BA3B2" }}>
                    <span>#{String(idx + 1).padStart(2, "0")}</span>
                    <span style={{ color: isTriptych ? "#A3D977" : clip.mode === "full_broll" ? "#6CA8D6" : "#E2A83B" }}>
                      {isTriptych ? "3-SPLIT" : clip.mode === "full_broll" ? "B-ROLL" : clip.sceneType}
                    </span>
                  </div>
                  <div style={{ fontSize: 11, color: "#F3EFE6", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                    {clip.text || "(Empty cut)"}
                  </div>
                </div>
              );
            })}
          </div>

          {/* Track 2: Voice / Audio */}
          <div style={{ marginTop: 14, position: "relative", height: 48 }}>
            <div style={trackLabelStyle}>AUDIO / SUBTITLE</div>
            {project.clips.map((clip) => {
              const left = clip.startFrame * PX_PER_FRAME;
              const width = Math.max(44, clip.durationInFrames * PX_PER_FRAME);
              return (
                <div
                  key={clip.id + "_audio"}
                  onClick={() => {
                    onSelectClip(clip.id);
                    onSeek(clip.startFrame);
                  }}
                  style={{
                    position: "absolute",
                    left,
                    top: 18,
                    width,
                    height: 28,
                    backgroundColor: clip.audio ? "#1B2A24" : "#181A1F",
                    border: `1px solid ${clip.audio ? "#2E6A52" : "#282C34"}`,
                    padding: "4px 8px",
                    fontSize: 10,
                    fontFamily: "ui-monospace, monospace",
                    color: clip.audio ? "#85D6B5" : "#666C78",
                    whiteSpace: "nowrap",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    cursor: "pointer",
                  }}
                >
                  {clip.audio ? clip.audio.split("/").pop() : "no audio"} · {(clip.durationInFrames / project.fps).toFixed(1)}s
                </div>
              );
            })}
          </div>

          {/* Playhead */}
          <div
            style={{
              position: "absolute",
              top: 0,
              bottom: 0,
              left: currentFrame * PX_PER_FRAME,
              width: 2,
              backgroundColor: "#D9383A",
              pointerEvents: "none",
              zIndex: 20,
            }}
          >
            <div style={{ width: 10, height: 10, backgroundColor: "#D9383A", marginLeft: -4 }} />
          </div>
        </div>
      </div>
    </div>
  );
};

const trackLabelStyle: React.CSSProperties = {
  fontSize: 9,
  fontFamily: "ui-monospace, monospace",
  letterSpacing: "0.1em",
  color: "#5E6573",
  marginBottom: 4,
};

const btnStyle = (bg: string, color: string): React.CSSProperties => ({
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  backgroundColor: bg,
  color,
  border: "1px solid #2A303C",
  padding: "4px 10px",
  fontSize: 11,
  cursor: "pointer",
});
