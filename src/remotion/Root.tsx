import React from "react";
import { Composition } from "remotion";
import { PressCutComposition } from "./PressCutComposition";
import defaultProject from "../../projects/shorts_01.json";
import { PressCutProject } from "../types/project";

const project = defaultProject as PressCutProject;

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="PressCut"
      component={PressCutComposition}
      durationInFrames={project.totalFrames}
      fps={project.fps}
      width={project.width}
      height={project.height}
      defaultProps={{ project, isBrowserPlayer: false }}
    />
  );
};
