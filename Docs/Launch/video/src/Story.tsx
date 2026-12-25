import React from "react";
import {
  AbsoluteFill, Easing, OffthreadVideo, Sequence, interpolate, spring, staticFile,
  useCurrentFrame, useVideoConfig,
} from "remotion";

// The story preview: real recordings of the app, one scene per feature, each
// with a caption that names what it does. Taps and swipes the recording
// script made are drawn as touches, so the footage reads as somebody using it.

export type Touch = { t: number; x: number; y: number; to?: [number, number]; dur?: number };
export type Scene = {
  clip: string;          // public/clips/<file>
  from: number;          // seconds into the clip
  dur: number;           // seconds on screen
  rate?: number;         // playback speed of the take
  title: string;         // *word* is highlighted
  kick?: string;
  tone?: string;         // highlight gradient key
  touches?: Touch[];     // t is seconds into the scene; x, y in points (402 x 874)
  zoom?: { at: number; scale: number; x: number; y: number; dur?: number }; // ease into a part of the screen
};
export type StoryProps = { lang: string; scenes: Scene[]; end: { title: string; sub: string } };

const FPS = 30;
const XF = 9;                // crossfade frames
const END = 75;              // end card frames
const PT = 886 / 402;        // points -> pixels

export const storyFrames = (p: StoryProps) =>
  p.scenes.reduce((a, s) => a + Math.round(s.dur * FPS) - XF, 0) + XF + END;

const TONES: Record<string, [string, string, string]> = {
  violet: ["#c4b5fd", "#f0abfc", "rgba(124,58,237,.9)"],
  warm: ["#fdba74", "#fb7185", "rgba(234,88,12,.9)"],
  green: ["#6ee7b7", "#a7f3d0", "rgba(16,185,129,.9)"],
  pink: ["#f9a8d4", "#fda4af", "rgba(236,72,153,.9)"],
  amber: ["#fcd34d", "#fdba74", "rgba(245,158,11,.9)"],
  blue: ["#93c5fd", "#c4b5fd", "rgba(59,130,246,.9)"],
  teal: ["#5eead4", "#c4b5fd", "rgba(20,184,166,.9)"],
};

const Title: React.FC<{ text: string; tone: string }> = ({ text, tone }) => {
  const [a, b] = TONES[tone] ?? TONES.violet;
  const parts = text.split(/(\*[^*]+\*)/g).filter(Boolean);
  return (
    <>
      {parts.map((p, i) =>
        p.startsWith("*") ? (
          <span key={i} style={{ background: `linear-gradient(100deg, ${a}, ${b})`, WebkitBackgroundClip: "text", color: "transparent" }}>
            {p.slice(1, -1).split("|").map((q, j) => (j ? [<br key={j} />, q] : q))}
          </span>
        ) : (
          <React.Fragment key={i}>{p.split("|").map((q, j) => (j ? [<br key={j} />, q] : q))}</React.Fragment>
        ),
      )}
    </>
  );
};

const Caption: React.FC<{ scene: Scene; frames: number }> = ({ scene, frames }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const tone = scene.tone ?? "violet";
  const inS = spring({ frame: frame - 3, fps, config: { damping: 16, stiffness: 140 } });
  const out = interpolate(frame, [frames - XF - 6, frames - XF + 2], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const [, , glow] = TONES[tone] ?? TONES.violet;
  return (
    <div style={{
      position: "absolute", left: 36, right: 36, top: 150, padding: "30px 34px 34px", borderRadius: 44,
      background: "rgba(17,9,38,.82)", border: "2px solid rgba(255,255,255,.14)",
      boxShadow: `0 30px 70px rgba(0,0,0,.55), 0 0 90px ${glow.replace(".9", ".35")}`,
      backdropFilter: "blur(24px)", color: "#fff", textAlign: "center",
      transform: `translateY(${(1 - inS) * -40}px) scale(${0.94 + 0.06 * inS})`, opacity: Math.min(inS, out),
      fontFamily: "-apple-system, 'SF Pro Display', 'Helvetica Neue', sans-serif",
    }}>
      {scene.kick ? (
        <div style={{ fontSize: 26, fontWeight: 650, letterSpacing: ".04em", color: "#d8ccff", marginBottom: 12, textTransform: "uppercase" }}>
          {scene.kick}
        </div>
      ) : null}
      <div style={{ fontSize: 58, lineHeight: 1.05, fontWeight: 800, letterSpacing: "-.035em" }}>
        <Title text={scene.title} tone={tone} />
      </div>
    </div>
  );
};

const Touches: React.FC<{ touches: Touch[] }> = ({ touches }) => {
  const frame = useCurrentFrame();
  return (
    <>
      {touches.map((t, i) => {
        const start = Math.round(t.t * FPS);
        const len = Math.round((t.dur ?? (t.to ? 0.4 : 0.25)) * FPS);
        const f = frame - start;
        if (f < -4 || f > len + 12) return null;
        const p = interpolate(f, [0, len], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: Easing.inOut(Easing.cubic) });
        const x = (t.to ? t.x + (t.to[0] - t.x) * p : t.x) * PT;
        const y = (t.to ? t.y + (t.to[1] - t.y) * p : t.y) * PT - 3;
        const on = interpolate(f, [-4, 0, len, len + 12], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
        const ring = interpolate(f, [len - 2, len + 12], [1, 2.1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
        return (
          <React.Fragment key={i}>
            <div style={{ position: "absolute", left: x - 44, top: y - 44, width: 88, height: 88, borderRadius: 44,
              border: "4px solid rgba(255,255,255,.75)", transform: `scale(${ring})`, opacity: on * (2.1 - ring) }} />
            <div style={{ position: "absolute", left: x - 34, top: y - 34, width: 68, height: 68, borderRadius: 34,
              background: "rgba(255,255,255,.42)", boxShadow: "0 0 0 3px rgba(255,255,255,.55), 0 10px 30px rgba(0,0,0,.35)", opacity: on }} />
          </React.Fragment>
        );
      })}
    </>
  );
};

const SceneView: React.FC<{ scene: Scene; frames: number; first?: boolean }> = ({ scene, frames, first }) => {
  const frame = useCurrentFrame();
  const fade = first ? 1 : interpolate(frame, [0, XF], [0, 1], { extrapolateRight: "clamp" });
  let transform = "none";
  if (scene.zoom) {
    const z = scene.zoom; const a = Math.round(z.at * FPS); const d = Math.round((z.dur ?? 0.7) * FPS);
    const k = interpolate(frame, [a, a + d], [1, z.scale], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: Easing.inOut(Easing.cubic) });
    transform = `scale(${k})`;
    return (
      <AbsoluteFill style={{ opacity: fade }}>
        <AbsoluteFill style={{ transform, transformOrigin: `${z.x * PT}px ${z.y * PT}px` }}>
          <OffthreadVideo src={staticFile(`clips/${scene.clip}`)} startFrom={Math.round(scene.from * FPS)} playbackRate={scene.rate ?? 1} muted />
          <Touches touches={scene.touches ?? []} />
        </AbsoluteFill>
        <Caption scene={scene} frames={frames} />
      </AbsoluteFill>
    );
  }
  return (
    <AbsoluteFill style={{ opacity: fade }}>
      <OffthreadVideo src={staticFile(`clips/${scene.clip}`)} startFrom={Math.round(scene.from * FPS)} playbackRate={scene.rate ?? 1} muted />
      <Touches touches={scene.touches ?? []} />
      <Caption scene={scene} frames={frames} />
    </AbsoluteFill>
  );
};

const EndCard: React.FC<{ title: string; sub: string }> = ({ title, sub }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const s = spring({ frame, fps, config: { damping: 14 } });
  return (
    <AbsoluteFill style={{
      background: "radial-gradient(ellipse 80% 40% at 50% 55%, rgba(124,58,237,.6), transparent 70%), linear-gradient(180deg,#1b0d3b,#0b0519)",
      justifyContent: "center", alignItems: "center", color: "#fff", textAlign: "center",
      fontFamily: "-apple-system, 'SF Pro Display', 'Helvetica Neue', sans-serif",
      opacity: interpolate(frame, [0, XF], [0, 1], { extrapolateRight: "clamp" }),
    }}>
      <img src={staticFile("icon.png")} style={{ width: 230, height: 230, borderRadius: 52, transform: `scale(${0.8 + 0.2 * s})`,
        boxShadow: "0 30px 80px rgba(0,0,0,.5)" }} />
      <div style={{ marginTop: 56, fontSize: 84, fontWeight: 800, letterSpacing: "-.04em", opacity: s }}>{title}</div>
      <div style={{ marginTop: 18, fontSize: 42, fontWeight: 500, color: "#cfc0fb", opacity: s, padding: "0 60px" }}>{sub}</div>
    </AbsoluteFill>
  );
};

export const Story: React.FC<StoryProps> = ({ scenes, end }) => {
  let at = 0;
  return (
    <AbsoluteFill style={{ background: "#0b0519" }}>
      {scenes.map((s, i) => {
        const frames = Math.round(s.dur * FPS);
        const seq = (
          <Sequence key={i} from={at} durationInFrames={frames}>
            <SceneView scene={s} frames={frames} first={i === 0} />
          </Sequence>
        );
        at += frames - XF;
        return seq;
      })}
      <Sequence from={at} durationInFrames={END + XF}>
        <EndCard {...end} />
      </Sequence>
    </AbsoluteFill>
  );
};
