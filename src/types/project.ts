export interface BrollItem {
  src: string;
  label?: string;
  credit?: string;
  startFrom?: number;
}

export interface BrollConfig {
  src?: string;
  credit?: string;
  startFrom?: number;
  cuts?: BrollItem[];
  layout?: "split" | "triptych";
  items?: BrollItem[];
}

/**
 * Atomic Cut Clip on the PressCut timeline.
 * Each clip owns its timing, subtitle phrasing, B-roll, visual overlay scene, and audio track.
 */
export interface CutClip {
  id: string;
  sceneType: string; // Registered in src/scenes/registry.ts
  kicker: string;
  headline: string;
  accent: string;
  mode: "overlay" | "full_broll";
  text: string;
  chunks: string[];
  audio?: string;
  broll?: BrollConfig;
  startFrame: number;
  durationInFrames: number;
  gapAfterFrames: number;
}

export interface PressCutProject {
  id: string;
  title: string;
  format: "shorts" | "longform";
  fps: number;
  width: number;
  height: number;
  totalFrames: number;
  brandSymbol?: string;
  clips: CutClip[];
}

/**
 * Deterministically recomputes startFrame and totalFrames across all clips
 * whenever clips are added, deleted, reordered, trimmed, or gap-adjusted.
 */
export function recalculateTimeline(project: PressCutProject): PressCutProject {
  let cursor = 0;
  const clips = project.clips.map((clip) => {
    const durationInFrames = Math.max(15, Math.round(clip.durationInFrames));
    const gapAfterFrames = Math.max(0, Math.round(clip.gapAfterFrames ?? 5));
    const next: CutClip = {
      ...clip,
      startFrame: cursor,
      durationInFrames,
      gapAfterFrames,
    };
    cursor += durationInFrames + gapAfterFrames;
    return next;
  });

  const outroTail = project.fps; // 1s hold on final clip
  return {
    ...project,
    clips,
    totalFrames: Math.max(project.fps * 2, cursor + outroTail),
  };
}

export function formatTimecode(frame: number, fps: number): string {
  const totalSec = Math.max(0, frame) / fps;
  const mins = Math.floor(totalSec / 60);
  const secs = Math.floor(totalSec % 60);
  const remFrames = Math.floor(frame % fps);
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}.${String(remFrames).padStart(2, "0")}`;
}
