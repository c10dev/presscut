import { loadFont as loadNotoSerifKR } from "@remotion/google-fonts/NotoSerifKR";
import { loadFont as loadNotoSansKR } from "@remotion/google-fonts/NotoSansKR";
import { loadFont as loadIBMPlexMono } from "@remotion/google-fonts/IBMPlexMono";

const serif = loadNotoSerifKR("normal", { weights: ["700", "900"], ignoreTooManyRequestsWarning: true });
const sans = loadNotoSansKR("normal", { weights: ["500", "700", "900"], ignoreTooManyRequestsWarning: true });
const mono = loadIBMPlexMono("normal", { weights: ["500", "600", "700"], ignoreTooManyRequestsWarning: true });

export const FONTS = {
  serif: serif.fontFamily,
  sans: sans.fontFamily,
  mono: mono.fontFamily,
} as const;

export const COLORS = {
  ink: "#0B0C0E",
  paper: "#F3EFE6",
  paperDim: "rgba(243, 239, 230, 0.62)",
  paperFaint: "rgba(243, 239, 230, 0.36)",
  hairline: "rgba(243, 239, 230, 0.18)",
  hairlineStrong: "rgba(243, 239, 230, 0.42)",
  vermilion: "#D9383A",
  steel: "#6CA8D6",
  amber: "#E2A83B",
} as const;

export const LAYOUT = {
  marginX: 72,
  topSafe: 96,
  bottomSafe: 210,
  radius: 0,
} as const;

export const TYPE = {
  micro: {
    fontFamily: FONTS.mono,
    fontSize: 19,
    fontWeight: 600,
    letterSpacing: "0.14em",
    textTransform: "uppercase" as const,
  },
  masthead: {
    fontFamily: FONTS.serif,
    fontSize: 34,
    fontWeight: 700,
    letterSpacing: "-0.02em",
    lineHeight: 1.25,
  },
  subtitle: {
    fontFamily: FONTS.sans,
    fontSize: 48,
    fontWeight: 700,
    letterSpacing: "-0.02em",
    lineHeight: 1.36,
  },
  metricHero: {
    fontFamily: FONTS.mono,
    fontSize: 108,
    fontWeight: 700,
    letterSpacing: "-0.04em",
    lineHeight: 1.0,
  },
} as const;
