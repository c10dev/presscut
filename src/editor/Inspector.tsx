import React from "react";
import { Upload } from "lucide-react";
import { SCENE_LIST } from "../scenes/registry";
import { CutClip } from "../types/project";

interface InspectorProps {
  clip: CutClip | null;
  fps: number;
  mediaBroll: string[];
  mediaAudio: string[];
  onChange: (patch: Partial<CutClip>) => void;
  onUploadFile: (kind: "broll" | "audio", file: File) => Promise<void>;
}

export const Inspector: React.FC<InspectorProps> = ({
  clip,
  fps,
  mediaBroll,
  mediaAudio,
  onChange,
  onUploadFile,
}) => {
  if (!clip) {
    return (
      <div style={{ width: 360, backgroundColor: "#0E1015", borderLeft: "1px solid #22262E", padding: 24, color: "#7B8290", fontSize: 13 }}>
        타임라인에서 컷을 선택하면 타이밍·자막·B-roll을 편집할 수 있습니다.
      </div>
    );
  }

  return (
    <div style={{ width: 370, backgroundColor: "#0E1015", borderLeft: "1px solid #22262E", overflowY: "auto", padding: "18px 20px", display: "flex", flexDirection: "column", gap: 18 }}>
      <div style={{ borderBottom: "1px solid #22262E", paddingBottom: 12 }}>
        <div style={{ fontSize: 10, fontFamily: "ui-monospace, monospace", color: "#D9383A", letterSpacing: "0.12em" }}>
          CLIP INSPECTOR · {clip.id.toUpperCase()}
        </div>
        <div style={{ fontSize: 15, fontWeight: 700, marginTop: 4 }}>{clip.headline}</div>
      </div>

      {/* Mode & Scene Template */}
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
        <div>
          <label style={labelStyle}>DISPLAY MODE</label>
          <select
            value={clip.mode}
            onChange={(e) => onChange({ mode: e.target.value as "overlay" | "full_broll" })}
            style={inputStyle}
          >
            <option value="full_broll">Full B-roll (실사/분할)</option>
            <option value="overlay">Graphic Overlay (스위스)</option>
          </select>
        </div>
        <div>
          <label style={labelStyle}>SCENE TEMPLATE</label>
          <select
            value={clip.sceneType}
            onChange={(e) => onChange({ sceneType: e.target.value })}
            style={inputStyle}
          >
            {SCENE_LIST.map((s) => (
              <option key={s.id} value={s.id}>
                {s.label}
              </option>
            ))}
          </select>
        </div>
      </div>

      {/* Timing Sliders */}
      <div style={{ borderTop: "1px solid #1C2028", paddingTop: 14 }}>
        <label style={labelStyle}>
          DURATION — {clip.durationInFrames}f ({(clip.durationInFrames / fps).toFixed(2)}s)
        </label>
        <input
          type="range"
          min={15}
          max={450}
          value={clip.durationInFrames}
          onChange={(e) => onChange({ durationInFrames: Number(e.target.value) })}
          style={{ width: "100%", accentColor: "#D9383A" }}
        />

        <label style={{ ...labelStyle, marginTop: 10 }}>
          GAP AFTER CUT — {clip.gapAfterFrames}f ({(clip.gapAfterFrames / fps).toFixed(2)}s)
        </label>
        <input
          type="range"
          min={0}
          max={60}
          value={clip.gapAfterFrames}
          onChange={(e) => onChange({ gapAfterFrames: Number(e.target.value) })}
          style={{ width: "100%", accentColor: "#6CA8D6" }}
        />
      </div>

      {/* Subtitle Chunks (1 line = 1 rhythmic subtitle beat) */}
      <div style={{ borderTop: "1px solid #1C2028", paddingTop: 14 }}>
        <label style={labelStyle}>SUBTITLE CHUNKS (Enter로 호흡 분할)</label>
        <textarea
          rows={4}
          value={(clip.chunks || []).join("\n")}
          onChange={(e) => {
            const chunks = e.target.value.split("\n").filter((l) => l.trim().length > 0);
            onChange({ chunks, text: chunks.join(" ") });
          }}
          style={{ ...inputStyle, fontFamily: "inherit", lineHeight: 1.5, resize: "vertical" }}
        />
      </div>

      {/* Kicker & Headline */}
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
        <div>
          <label style={labelStyle}>KICKER</label>
          <input value={clip.kicker} onChange={(e) => onChange({ kicker: e.target.value })} style={inputStyle} />
        </div>
        <div>
          <label style={labelStyle}>HEADLINE</label>
          <input value={clip.headline} onChange={(e) => onChange({ headline: e.target.value })} style={inputStyle} />
        </div>
      </div>

      {/* B-roll Picker & Upload */}
      <div style={{ borderTop: "1px solid #1C2028", paddingTop: 14 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 6 }}>
          <label style={{ ...labelStyle, marginBottom: 0 }}>B-ROLL SOURCE</label>
          <label style={uploadBtnStyle}>
            <Upload size={11} /> Upload
            <input
              type="file"
              accept="image/*,video/*"
              style={{ display: "none" }}
              onChange={(e) => {
                const f = e.target.files?.[0];
                if (f) onUploadFile("broll", f);
              }}
            />
          </label>
        </div>
        <select
          value={clip.broll?.src || ""}
          onChange={(e) =>
            onChange({
              broll: {
                ...clip.broll,
                layout: undefined,
                items: undefined,
                cuts: undefined,
                src: e.target.value || undefined,
              },
            })
          }
          style={inputStyle}
        >
          <option value="">(Keep current / Triptych / None)</option>
          {mediaBroll.map((m) => (
            <option key={m} value={m}>
              {m}
            </option>
          ))}
        </select>

        <label style={{ ...labelStyle, marginTop: 10 }}>SOURCE CREDIT</label>
        <input
          value={clip.broll?.credit || ""}
          onChange={(e) => onChange({ broll: { ...clip.broll, credit: e.target.value } })}
          placeholder="e.g. NASA / 영화 <프로젝트 헤일메리>"
          style={inputStyle}
        />
      </div>

      {/* Voice Audio Picker & Upload */}
      <div style={{ borderTop: "1px solid #1C2028", paddingTop: 14 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 6 }}>
          <label style={{ ...labelStyle, marginBottom: 0 }}>VOICE / AUDIO TRACK</label>
          <label style={uploadBtnStyle}>
            <Upload size={11} /> Upload Audio
            <input
              type="file"
              accept="audio/*"
              style={{ display: "none" }}
              onChange={(e) => {
                const f = e.target.files?.[0];
                if (f) onUploadFile("audio", f);
              }}
            />
          </label>
        </div>
        <select value={clip.audio || ""} onChange={(e) => onChange({ audio: e.target.value || undefined })} style={inputStyle}>
          <option value="">(No audio)</option>
          {mediaAudio.map((a) => (
            <option key={a} value={a}>
              {a}
            </option>
          ))}
        </select>
      </div>
    </div>
  );
};

const labelStyle: React.CSSProperties = {
  display: "block",
  fontSize: 10,
  fontFamily: "ui-monospace, monospace",
  letterSpacing: "0.08em",
  color: "#8A92A0",
  marginBottom: 6,
};

const inputStyle: React.CSSProperties = {
  width: "100%",
  backgroundColor: "#141821",
  color: "#F3EFE6",
  border: "1px solid #282E3A",
  padding: "7px 9px",
  fontSize: 12,
  outline: "none",
};

const uploadBtnStyle: React.CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  fontSize: 10,
  color: "#6CA8D6",
  cursor: "pointer",
  border: "1px solid #2C4156",
  padding: "2px 7px",
};
