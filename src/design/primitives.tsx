import React from "react";
import { interpolate } from "remotion";
import { COLORS, FONTS, LAYOUT, TYPE } from "./tokens";

export const Hairline: React.FC<{
  localFrame?: number;
  delay?: number;
  color?: string;
  thickness?: number;
  style?: React.CSSProperties;
}> = ({ localFrame = 999, delay = 0, color = COLORS.hairline, thickness = 1, style }) => {
  const widthPct = interpolate(localFrame, [delay, delay + 14], [0, 100], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  return <div style={{ width: `${widthPct}%`, height: thickness, backgroundColor: color, ...style }} />;
};

export const EditorialDataRow: React.FC<{
  index: string;
  label: string;
  value: string;
  valueColor?: string;
  localFrame: number;
  delay: number;
}> = ({ index, label, value, valueColor = COLORS.paper, localFrame, delay }) => {
  const opacity = interpolate(localFrame, [delay, delay + 10], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const ty = interpolate(localFrame, [delay, delay + 12], [14, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });

  return (
    <div style={{ opacity, transform: `translateY(${ty}px)` }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", padding: "24px 0" }}>
        <div style={{ display: "flex", alignItems: "baseline", gap: 22 }}>
          <span style={{ ...TYPE.micro, color: COLORS.paperFaint }}>{index}</span>
          <span style={{ fontFamily: FONTS.mono, fontSize: 28, fontWeight: 500, color: COLORS.paper, letterSpacing: "0.04em" }}>
            {label}
          </span>
        </div>
        <span style={{ fontFamily: FONTS.mono, fontSize: 26, fontWeight: 700, color: valueColor, letterSpacing: "0.1em" }}>
          {value}
        </span>
      </div>
      <Hairline localFrame={localFrame} delay={delay + 2} color={COLORS.hairline} />
    </div>
  );
};

export function chunkKoreanSubtitle(text: string, maxChars = 19): string[] {
  const clauses = text.split(/(?<=[,?])\s+/).map((s) => s.trim()).filter(Boolean);
  const chunks: string[] = [];
  for (const clause of clauses) {
    if (clause.length <= maxChars) {
      chunks.push(clause);
      continue;
    }
    const words = clause.split(/\s+/);
    const numChunks = Math.ceil(clause.length / maxChars);
    const targetLen = Math.ceil(clause.length / numChunks);
    let current = "";
    for (let i = 0; i < words.length; i++) {
      const w = words[i];
      const remaining = words.length - 1 - i;
      if (!current) current = w;
      else if ((current + " " + w).length <= targetLen + 3 || (remaining === 0 && w.length <= 5)) current += " " + w;
      else {
        chunks.push(current);
        current = w;
      }
    }
    if (current) chunks.push(current);
  }
  return chunks.length > 0 ? chunks : [text];
}

export const CinematicSubtitle: React.FC<{
  text: string;
  customChunks?: string[];
  localFrame: number;
  durationInFrames: number;
  isLongform?: boolean;
}> = ({ text, customChunks, localFrame, durationInFrames, isLongform = false }) => {
  const chunks = customChunks && customChunks.length > 0 ? customChunks : chunkKoreanSubtitle(text, isLongform ? 28 : 19);
  const totalWeight = chunks.reduce((acc, c) => acc + Math.max(4, c.length), 0);
  const progress = Math.min(0.999, Math.max(0, localFrame / Math.max(1, durationInFrames)));
  let acc = 0;
  let activeIdx = 0;
  let chunkStartRatio = 0;
  for (let i = 0; i < chunks.length; i++) {
    const w = Math.max(4, chunks[i].length) / totalWeight;
    if (progress < acc + w || i === chunks.length - 1) {
      activeIdx = i;
      chunkStartRatio = acc;
      break;
    }
    acc += w;
  }

  const chunkLocalFrame = Math.max(0, localFrame - chunkStartRatio * durationInFrames);
  const opacity = interpolate(chunkLocalFrame, [0, 4], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const ty = interpolate(chunkLocalFrame, [0, 5], [6, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });

  return (
    <div
      style={{
        position: "absolute",
        bottom: isLongform ? 76 : LAYOUT.bottomSafe + 24,
        left: LAYOUT.marginX,
        right: isLongform ? LAYOUT.marginX : LAYOUT.marginX + 64,
        textAlign: isLongform ? "center" : "left",
        opacity,
        transform: `translateY(${ty}px)`,
      }}
    >
      <div
        style={{
          ...TYPE.subtitle,
          fontSize: isLongform ? 44 : 48,
          color: COLORS.paper,
          wordBreak: "keep-all",
          textShadow: "0 4px 28px rgba(0,0,0,0.96), 0 1px 4px rgba(0,0,0,0.98)",
        }}
      >
        {chunks[activeIdx]}
      </div>
    </div>
  );
};
