import React, { useEffect, useRef, useState } from "react";
import { Player, PlayerRef } from "@remotion/player";
import { Film, Monitor, Save, Smartphone } from "lucide-react";
import { PressCutComposition } from "../remotion/PressCutComposition";
import { CutClip, PressCutProject, recalculateTimeline } from "../types/project";
import { Inspector } from "./Inspector";
import { Timeline } from "./Timeline";

export const App: React.FC = () => {
  const [project, setProject] = useState<PressCutProject | null>(null);
  const [selectedClipId, setSelectedClipId] = useState<string | null>(null);
  const [currentFrame, setCurrentFrame] = useState(0);
  const [mediaBroll, setMediaBroll] = useState<string[]>([]);
  const [mediaAudio, setMediaAudio] = useState<string[]>([]);
  const [status, setStatus] = useState("Ready");
  const [rendering, setRendering] = useState(false);

  const playerRef = useRef<PlayerRef>(null);

  const loadData = async () => {
    const [projRes, mediaRes] = await Promise.all([
      fetch("/api/projects/shorts_01"),
      fetch("/api/media"),
    ]);
    const proj: PressCutProject = await projRes.json();
    const media = await mediaRes.json();
    const normalized = recalculateTimeline(proj);
    setProject(normalized);
    setSelectedClipId(normalized.clips[0]?.id ?? null);
    setMediaBroll(media.broll || []);
    setMediaAudio(media.audio || []);
  };

  useEffect(() => {
    loadData();
  }, []);

  // Poll playhead frame smoothly from Remotion Player
  useEffect(() => {
    const id = window.setInterval(() => {
      const f = playerRef.current?.getCurrentFrame();
      if (typeof f === "number") setCurrentFrame(f);
    }, 60);
    return () => window.clearInterval(id);
  }, []);

  if (!project) {
    return (
      <div style={{ height: "100%", display: "flex", alignItems: "center", justifyContent: "center", color: "#8A92A0" }}>
        Loading PressCut Studio...
      </div>
    );
  }

  const updateProject = (updater: (prev: PressCutProject) => PressCutProject) => {
    setProject((prev) => (prev ? recalculateTimeline(updater(prev)) : prev));
  };

  const selectedClip = project.clips.find((c) => c.id === selectedClipId) ?? null;

  const handlePatchClip = (patch: Partial<CutClip>) => {
    if (!selectedClipId) return;
    updateProject((prev) => ({
      ...prev,
      clips: prev.clips.map((c) => (c.id === selectedClipId ? { ...c, ...patch } : c)),
    }));
  };

  const handleAddClip = () => {
    const newClip: CutClip = {
      id: `clip_${Date.now().toString().slice(-4)}`,
      sceneType: "headline_card",
      kicker: "NEW SEGMENT",
      headline: "새 컷 헤드라인",
      accent: "#D9383A",
      mode: "overlay",
      text: "새로운 자막을 입력하세요.",
      chunks: ["새로운 자막을 입력하세요."],
      startFrame: 0,
      durationInFrames: project.fps * 3,
      gapAfterFrames: 5,
    };
    updateProject((prev) => ({ ...prev, clips: [...prev.clips, newClip] }));
    setSelectedClipId(newClip.id);
  };

  const handleDuplicateClip = (clipId: string) => {
    const idx = project.clips.findIndex((c) => c.id === clipId);
    if (idx < 0) return;
    const copy: CutClip = {
      ...structuredClone(project.clips[idx]),
      id: `clip_${Date.now().toString().slice(-4)}`,
    };
    updateProject((prev) => {
      const next = [...prev.clips];
      next.splice(idx + 1, 0, copy);
      return { ...prev, clips: next };
    });
    setSelectedClipId(copy.id);
  };

  const handleDeleteClip = (clipId: string) => {
    if (project.clips.length <= 1) return;
    updateProject((prev) => ({ ...prev, clips: prev.clips.filter((c) => c.id !== clipId) }));
    setSelectedClipId(project.clips.find((c) => c.id !== clipId)?.id ?? null);
  };

  const handleMoveClip = (clipId: string, dir: -1 | 1) => {
    const idx = project.clips.findIndex((c) => c.id === clipId);
    const target = idx + dir;
    if (idx < 0 || target < 0 || target >= project.clips.length) return;
    updateProject((prev) => {
      const next = [...prev.clips];
      const [item] = next.splice(idx, 1);
      next.splice(target, 0, item);
      return { ...prev, clips: next };
    });
  };

  const handleToggleFormat = () => {
    updateProject((prev) =>
      prev.format === "shorts"
        ? { ...prev, format: "longform", width: 1920, height: 1080 }
        : { ...prev, format: "shorts", width: 1080, height: 1920 }
    );
  };

  const handleSave = async () => {
    setStatus("Saving...");
    await fetch(`/api/projects/${project.id}`, {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(project),
    });
    setStatus("Saved ✓");
  };

  const handleRender = async () => {
    await handleSave();
    setRendering(true);
    setStatus("Rendering MP4...");
    try {
      const res = await fetch(`/api/render/${project.id}`, { method: "POST" });
      const data = await res.json();
      setStatus(data.ok ? `Rendered → ${data.output}` : `Render failed: ${data.error}`);
    } finally {
      setRendering(false);
    }
  };

  const handleUploadFile = async (kind: "broll" | "audio", file: File) => {
    const fd = new FormData();
    fd.append("file", file);
    setStatus(`Uploading ${file.name}...`);
    const res = await fetch(`/api/upload?kind=${kind}`, { method: "POST", body: fd });
    const data = await res.json();
    if (data.ok) {
      if (kind === "broll") {
        setMediaBroll((prev) => [...prev, data.src]);
        handlePatchClip({ broll: { ...selectedClip?.broll, src: data.src, layout: undefined, items: undefined, cuts: undefined } });
      } else {
        setMediaAudio((prev) => [...prev, data.src]);
        handlePatchClip({ audio: data.src });
      }
      setStatus(`Uploaded ${data.src}`);
    }
  };

  return (
    <div style={{ height: "100%", display: "flex", flexDirection: "column" }}>
      {/* Top NLE Toolbar */}
      <div
        style={{
          height: 50,
          backgroundColor: "#0E1015",
          borderBottom: "1px solid #22262E",
          padding: "0 18px",
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
          <span style={{ fontWeight: 900, letterSpacing: "0.08em", fontSize: 15 }}>
            PRESS<span style={{ color: "#D9383A" }}>CUT</span>
          </span>
          <span style={{ color: "#39404D" }}>|</span>
          <input
            value={project.title}
            onChange={(e) => updateProject((p) => ({ ...p, title: e.target.value }))}
            style={{
              background: "transparent",
              border: "none",
              color: "#F3EFE6",
              fontSize: 13,
              fontWeight: 600,
              width: 300,
              outline: "none",
            }}
          />
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
          <span style={{ fontSize: 11, fontFamily: "ui-monospace, monospace", color: "#8A92A0", marginRight: 6 }}>{status}</span>
          <button onClick={handleToggleFormat} style={topBtnStyle("#171B24", "#C7CCD6")}>
            {project.format === "shorts" ? <Smartphone size={14} /> : <Monitor size={14} />}
            {project.format === "shorts" ? "9:16 Shorts" : "16:9 Longform"}
          </button>
          <button onClick={handleSave} style={topBtnStyle("#171B24", "#F3EFE6")}>
            <Save size={14} /> Save
          </button>
          <button onClick={handleRender} disabled={rendering} style={topBtnStyle("#D9383A", "#FFFFFF")}>
            <Film size={14} /> {rendering ? "Rendering..." : "Render MP4"}
          </button>
        </div>
      </div>

      {/* Main Split Workspace: Live Player + Clip Inspector */}
      <div style={{ flex: 1, display: "flex", overflow: "hidden" }}>
        <div style={{ flex: 1, display: "flex", alignItems: "center", justifyContent: "center", backgroundColor: "#07080A", padding: 20, overflow: "hidden" }}>
          <Player
            ref={playerRef}
            component={PressCutComposition}
            inputProps={{ project, isBrowserPlayer: true }}
            durationInFrames={project.totalFrames}
            fps={project.fps}
            compositionWidth={project.width}
            compositionHeight={project.height}
            controls
            style={{
              maxHeight: "100%",
              maxWidth: "100%",
              aspectRatio: `${project.width} / ${project.height}`,
              boxShadow: "0 16px 60px rgba(0,0,0,0.7)",
              border: "1px solid #1E222B",
            }}
          />
        </div>

        <Inspector
          clip={selectedClip}
          fps={project.fps}
          mediaBroll={mediaBroll}
          mediaAudio={mediaAudio}
          onChange={handlePatchClip}
          onUploadFile={handleUploadFile}
        />
      </div>

      {/* Bottom Interactive Multi-Track Timeline */}
      <Timeline
        project={project}
        currentFrame={currentFrame}
        selectedClipId={selectedClipId}
        onSelectClip={setSelectedClipId}
        onSeek={(frame) => {
          playerRef.current?.seekTo(frame);
          setCurrentFrame(frame);
        }}
        onAddClip={handleAddClip}
        onDuplicateClip={handleDuplicateClip}
        onDeleteClip={handleDeleteClip}
        onMoveClip={handleMoveClip}
      />
    </div>
  );
};

const topBtnStyle = (bg: string, color: string): React.CSSProperties => ({
  display: "inline-flex",
  alignItems: "center",
  gap: 6,
  backgroundColor: bg,
  color,
  border: "1px solid #2A303C",
  padding: "6px 12px",
  fontSize: 12,
  fontWeight: 600,
  cursor: "pointer",
});
