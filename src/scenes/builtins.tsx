import React from "react";
import { interpolate } from "remotion";
import { EditorialDataRow, Hairline } from "../design/primitives";
import { COLORS, FONTS, LAYOUT, TYPE } from "../design/tokens";
import { CutClip } from "../types/project";

export interface SceneComponentProps {
  localFrame: number;
  clip: CutClip;
}

export const RadarBlackoutScene: React.FC<SceneComponentProps> = ({ localFrame }) => {
  const sweepDeg = (localFrame * 3.4) % 360;
  const pulse = Math.sin(localFrame * 0.22) * 0.5 + 0.5;
  return (
    <div style={{ width: "100%", height: "100%", padding: `0 ${LAYOUT.marginX}px`, display: "flex", flexDirection: "column", justifyContent: "center", gap: 44 }}>
      <div style={{ display: "flex", justifyContent: "center" }}>
        <svg width="380" height="380" viewBox="0 0 420 420">
          <defs>
            <radialGradient id="pcRadar" cx="50%" cy="50%" r="50%">
              <stop offset="0%" stopColor={COLORS.vermilion} stopOpacity="0.28" />
              <stop offset="100%" stopColor={COLORS.vermilion} stopOpacity="0" />
            </radialGradient>
          </defs>
          {[64, 124, 184].map((r, i) => (
            <circle key={r} cx="210" cy="210" r={r} fill="none" stroke={COLORS.paper} strokeOpacity={i === 2 ? 0.34 : 0.14} strokeWidth="1" strokeDasharray={i === 1 ? "3 5" : undefined} />
          ))}
          <line x1="210" y1="16" x2="210" y2="404" stroke={COLORS.paper} strokeOpacity="0.12" strokeWidth="1" />
          <line x1="16" y1="210" x2="404" y2="210" stroke={COLORS.paper} strokeOpacity="0.12" strokeWidth="1" />
          <g transform={`rotate(${sweepDeg} 210 210)`}>
            <path d="M 210 210 L 210 26 A 184 184 0 0 1 340 80 Z" fill="url(#pcRadar)" />
            <line x1="210" y1="210" x2="210" y2="26" stroke={COLORS.vermilion} strokeWidth="1.5" />
          </g>
          {[{ x: 142, y: 132 }, { x: 288, y: 170 }, { x: 178, y: 294 }].map((p, idx) => (
            <g key={idx}>
              <circle cx={p.x} cy={p.y} r={7 + pulse * 5} fill="none" stroke={COLORS.vermilion} strokeOpacity="0.45" strokeWidth="1" />
              <circle cx={p.x} cy={p.y} r="3.5" fill={COLORS.vermilion} />
            </g>
          ))}
          <circle cx="210" cy="210" r="4" fill={COLORS.paper} />
        </svg>
      </div>
      <div>
        <Hairline localFrame={localFrame} delay={4} color={COLORS.hairlineStrong} />
        <EditorialDataRow index="01" label="GPS / GNSS" value="SIGNAL LOST" valueColor={COLORS.vermilion} localFrame={localFrame} delay={8} />
        <EditorialDataRow index="02" label="FINANCIAL SYNC" value="OFFLINE" valueColor={COLORS.vermilion} localFrame={localFrame} delay={16} />
        <EditorialDataRow index="03" label="MILITARY RADAR" value="BLIND" valueColor={COLORS.vermilion} localFrame={localFrame} delay={24} />
      </div>
    </div>
  );
};

export const ColdWarVsLeoScene: React.FC<SceneComponentProps> = ({ localFrame }) => {
  const topOp = interpolate(localFrame, [0, 12], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const botOp = interpolate(localFrame, [18, 32], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const rot = localFrame * 1.1;
  return (
    <div style={{ width: "100%", height: "100%", padding: `0 ${LAYOUT.marginX}px`, display: "flex", flexDirection: "column", justifyContent: "center", gap: 40 }}>
      <div style={{ opacity: topOp }}>
        <Hairline localFrame={localFrame} delay={0} color={COLORS.hairlineStrong} />
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", paddingTop: 28 }}>
          <div>
            <div style={{ ...TYPE.micro, color: COLORS.paperDim }}>ERA 01 · 1957—1969</div>
            <div style={{ fontFamily: FONTS.serif, fontSize: 52, fontWeight: 900, color: COLORS.paper, marginTop: 10 }}>체제 과시 · 달 착륙</div>
            <div style={{ fontFamily: FONTS.sans, fontSize: 26, color: COLORS.paperDim, marginTop: 8 }}>국가 주도 · 소수 대형 정지궤도 위성</div>
          </div>
          <svg width="108" height="108" viewBox="0 0 120 120">
            <circle cx="60" cy="60" r="46" fill="none" stroke={COLORS.paper} strokeOpacity="0.25" strokeWidth="1" />
            <circle cx="60" cy="60" r="18" fill={COLORS.paper} fillOpacity="0.88" />
            <line x1="60" y1="42" x2="60" y2="18" stroke={COLORS.paper} strokeWidth="2" />
            <polygon points="60,18 82,25 60,32" fill={COLORS.vermilion} />
          </svg>
        </div>
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 18, opacity: botOp }}>
        <div style={{ flex: 1, height: 1, backgroundColor: COLORS.steel, opacity: 0.45 }} />
        <span style={{ ...TYPE.micro, color: COLORS.steel }}>1991 GULF WAR · INFLECTION POINT</span>
        <div style={{ flex: 1, height: 1, backgroundColor: COLORS.steel, opacity: 0.45 }} />
      </div>
      <div style={{ opacity: botOp }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", paddingBottom: 28 }}>
          <div>
            <div style={{ ...TYPE.micro, color: COLORS.steel }}>ERA 02 · 2026 PROLIFERATED LEO</div>
            <div style={{ fontFamily: FONTS.serif, fontSize: 52, fontWeight: 900, color: COLORS.paper, marginTop: 10 }}>민간 위성 = 군사 인프라</div>
            <div style={{ fontFamily: FONTS.sans, fontSize: 26, color: COLORS.paper, marginTop: 8 }}>
              작동 위성 <span style={{ fontFamily: FONTS.mono, color: COLORS.steel, fontWeight: 700 }}>15,700+</span> · 전장 통신 · 드론 지휘
            </div>
          </div>
          <svg width="118" height="118" viewBox="0 0 130 130">
            <circle cx="65" cy="65" r="20" fill="none" stroke={COLORS.steel} strokeWidth="2" />
            {[36, 48, 59].map((r, i) => (
              <g key={r} transform={`rotate(${rot * (i % 2 === 0 ? 1 : -1.2) + i * 40} 65 65)`}>
                <circle cx="65" cy="65" r={r} fill="none" stroke={COLORS.steel} strokeOpacity="0.35" strokeWidth="1" strokeDasharray="2 4" />
                <circle cx={65 + r} cy="65" r="3" fill={COLORS.paper} />
                <circle cx={65 - r} cy="65" r="2.5" fill={COLORS.vermilion} />
              </g>
            ))}
          </svg>
        </div>
        <Hairline localFrame={localFrame} delay={22} color={COLORS.steel} thickness={2} />
      </div>
    </div>
  );
};

export const ThreePowersScene: React.FC<SceneComponentProps> = ({ localFrame }) => {
  const powers = [
    { code: "01 / USA", title: "‘골든 돔’ 우주 요격 위성", desc: "미사일 방어 구상 — 위성·발사체 파괴에도 전용 가능", accent: COLORS.steel, delay: 4 },
    { code: "02 / CHN", title: "위성 요격 시험 · 메가 위성군", desc: "2007 지상 ASAT · 궈왕(1.3만) + 첸판(1.5만) 구축", accent: COLORS.amber, delay: 20 },
    { code: "03 / RUS", title: "우주 기반 핵 EMP 무기 우려", desc: "1967 우주조약 정면 위반 · 저궤도 인프라 대량 마비", accent: COLORS.vermilion, delay: 36 },
  ];
  return (
    <div style={{ width: "100%", height: "100%", padding: `0 ${LAYOUT.marginX}px`, display: "flex", flexDirection: "column", justifyContent: "center" }}>
      <Hairline localFrame={localFrame} delay={0} color={COLORS.hairlineStrong} />
      {powers.map((p) => {
        const op = interpolate(localFrame, [p.delay, p.delay + 12], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
        const ty = interpolate(localFrame, [p.delay, p.delay + 12], [16, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
        return (
          <div key={p.code} style={{ opacity: op, transform: `translateY(${ty}px)` }}>
            <div style={{ padding: "32px 0" }}>
              <div style={{ ...TYPE.micro, color: p.accent, marginBottom: 10 }}>{p.code}</div>
              <div style={{ fontFamily: FONTS.serif, fontSize: 44, fontWeight: 900, color: COLORS.paper, lineHeight: 1.22 }}>{p.title}</div>
              <div style={{ fontFamily: FONTS.sans, fontSize: 25, color: COLORS.paperDim, marginTop: 10 }}>{p.desc}</div>
            </div>
            <Hairline localFrame={localFrame} delay={p.delay + 4} color={COLORS.hairline} />
          </div>
        );
      })}
    </div>
  );
};

export const DebrisCounterScene: React.FC<SceneComponentProps> = ({ localFrame }) => {
  const count = Math.round(interpolate(localFrame, [10, 85], [0, 1500000], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }));
  const rot = localFrame * 0.9;
  const dots = Array.from({ length: 48 }, (_, i) => {
    const angle = (i * 137.5 * Math.PI) / 180;
    const r = 104 + (i % 7) * 16;
    return { cx: 210 + Math.cos(angle) * r, cy: 210 + Math.sin(angle) * r, size: i % 6 === 0 ? 4 : 2.2, color: i % 5 === 0 ? COLORS.vermilion : i % 3 === 0 ? COLORS.amber : COLORS.paper };
  });
  return (
    <div style={{ width: "100%", height: "100%", padding: `0 ${LAYOUT.marginX}px`, display: "flex", flexDirection: "column", justifyContent: "center", gap: 28 }}>
      <div style={{ display: "flex", justifyContent: "center" }}>
        <svg width="390" height="390" viewBox="0 0 420 420">
          <circle cx="210" cy="210" r="72" fill="none" stroke={COLORS.steel} strokeWidth="1.5" />
          <circle cx="210" cy="210" r="134" fill="none" stroke={COLORS.paper} strokeOpacity="0.16" strokeDasharray="3 5" strokeWidth="1" />
          <circle cx="210" cy="210" r="196" fill="none" stroke={COLORS.vermilion} strokeOpacity="0.28" strokeWidth="1" />
          <g transform={`rotate(${rot} 210 210)`}>
            {dots.map((d, i) => <circle key={i} cx={d.cx} cy={d.cy} r={d.size} fill={d.color} fillOpacity="0.88" />)}
          </g>
          <text x="210" y="216" textAnchor="middle" fill={COLORS.paperDim} fontSize="18" fontWeight="600" fontFamily={FONTS.mono}>LEO 400—600KM</text>
        </svg>
      </div>
      <div>
        <Hairline localFrame={localFrame} delay={6} color={COLORS.hairlineStrong} />
        <div style={{ paddingTop: 24 }}>
          <div style={{ ...TYPE.micro, color: COLORS.amber }}>ESA MASTER MODEL · 1—10CM DEBRIS</div>
          <div style={{ ...TYPE.metricHero, color: COLORS.paper, marginTop: 10 }}>{count.toLocaleString("en-US")}</div>
          <div style={{ fontFamily: FONTS.serif, fontSize: 32, fontWeight: 700, color: COLORS.vermilion, marginTop: 12 }}>부수면 모두가 공멸 — 케슬러 신드롬</div>
        </div>
      </div>
    </div>
  );
};

export const EditorialQuoteScene: React.FC<SceneComponentProps> = ({ localFrame, clip }) => {
  const line1Op = interpolate(localFrame, [0, 12], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const line2Op = interpolate(localFrame, [22, 36], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <div style={{ width: "100%", height: "100%", padding: `0 ${LAYOUT.marginX}px`, display: "flex", flexDirection: "column", justifyContent: "center" }}>
      <div style={{ ...TYPE.micro, color: COLORS.vermilion, marginBottom: 24, opacity: line1Op }}>{clip.kicker}</div>
      <Hairline localFrame={localFrame} delay={4} color={COLORS.hairlineStrong} />
      <div style={{ padding: "42px 0", fontFamily: FONTS.serif, fontSize: 54, fontWeight: 900, lineHeight: 1.42, letterSpacing: "-0.025em", wordBreak: "keep-all" }}>
        <div style={{ color: COLORS.paperDim, opacity: line1Op }}>“지구가 평화롭지 않은 한,</div>
        <div style={{ color: COLORS.paper, marginTop: 10, opacity: line2Op }}>우주도 평화롭지 않을 것이다.”</div>
      </div>
      <Hairline localFrame={localFrame} delay={30} color={COLORS.hairline} />
      <div style={{ marginTop: 24, fontFamily: FONTS.mono, fontSize: 22, color: COLORS.paperDim, opacity: line2Op }}>
        JAMMING · CYBER · INSPECTOR SATELLITES
      </div>
    </div>
  );
};

export const HeadlineCardScene: React.FC<SceneComponentProps> = ({ localFrame, clip }) => {
  const op = interpolate(localFrame, [0, 12], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <div style={{ width: "100%", height: "100%", padding: `0 ${LAYOUT.marginX}px`, display: "flex", flexDirection: "column", justifyContent: "center", opacity: op }}>
      <div style={{ ...TYPE.micro, color: clip.accent, marginBottom: 20 }}>{clip.kicker}</div>
      <Hairline localFrame={localFrame} delay={2} color={COLORS.hairlineStrong} />
      <div style={{ padding: "36px 0", fontFamily: FONTS.serif, fontSize: 60, fontWeight: 900, lineHeight: 1.3, color: COLORS.paper, wordBreak: "keep-all" }}>
        {clip.headline}
      </div>
      <Hairline localFrame={localFrame} delay={8} color={COLORS.hairline} />
    </div>
  );
};
