import React from "react";
import {
  ColdWarVsLeoScene,
  DebrisCounterScene,
  EditorialQuoteScene,
  HeadlineCardScene,
  RadarBlackoutScene,
  SceneComponentProps,
} from "./builtins";
import { ThreePowersScene } from "./builtins";

export interface SceneDefinition {
  id: string;
  label: string;
  description: string;
  component: React.FC<SceneComponentProps>;
}

/**
 * EXTENSIBILITY POINT:
 * Register any new editorial motion-graphic scene here.
 * It will immediately appear in the PressCut Editor Inspector & Remotion renderer.
 */
export const SCENE_REGISTRY: Record<string, SceneDefinition> = {
  headline_card: {
    id: "headline_card",
    label: "Headline Card (Generic)",
    description: "Clean Swiss serif headline + hairline divider (works for any topic)",
    component: HeadlineCardScene,
  },
  radar_blackout: {
    id: "radar_blackout",
    label: "Orbital Radar + Data Table",
    description: "Sweeping radar scope with Swiss 1px tabular status rows",
    component: RadarBlackoutScene,
  },
  coldwar_vs_leo: {
    id: "coldwar_vs_leo",
    label: "Era Comparison (1969 vs 2026)",
    description: "Two-era editorial comparison with orbital SVG motifs",
    component: ColdWarVsLeoScene,
  },
  three_powers: {
    id: "three_powers",
    label: "3-Row Dossier List",
    description: "Numbered Swiss editorial dossier rows (USA / CHN / RUS)",
    component: ThreePowersScene,
  },
  debris_counter: {
    id: "debris_counter",
    label: "Animated Metric Counter",
    description: "Animated numeric count-up with orbital ring graphic",
    component: DebrisCounterScene,
  },
  editorial_quote: {
    id: "editorial_quote",
    label: "Editorial Pull Quote",
    description: "Boxless serif pull quote with subtle luminance contrast",
    component: EditorialQuoteScene,
  },
};

export const SCENE_LIST = Object.values(SCENE_REGISTRY);
