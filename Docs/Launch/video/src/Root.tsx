import React from "react";
import { Composition } from "remotion";
import { Story, storyFrames, StoryProps } from "./Story";

// One composition; the language, the clips and their captions come in as
// props (render.mjs reads story.json). 886 x 1920 at 30 fps is the App
// Preview size for the 6.9" and 6.3" iPhones.
export const Root: React.FC = () => (
  <Composition
    id="Story"
    component={Story}
    width={886}
    height={1920}
    fps={30}
    durationInFrames={900}
    defaultProps={{ lang: "en", scenes: [], end: { title: "", sub: "" } } as StoryProps}
    calculateMetadata={({ props }) => ({ durationInFrames: storyFrames(props as StoryProps) })}
  />
);
