// node render.mjs <lang> [rawDir]
// Converts the recorder's takes (vraw2/<lang>_<clip>.mov + .json) into
// public/clips/<lang>_<clip>.mp4, cuts each scene from its logged events,
// renders the Remotion story, then lays the generated pad under it.
import fs from 'fs'; import { execFileSync } from 'child_process'; import path from 'path';
const L = process.argv[2]; const RAW = process.argv[3] || process.env.VRAW;
const HERE = path.dirname(new URL(import.meta.url).pathname);
const story = JSON.parse(fs.readFileSync(path.join(HERE, 'story.json')))[L];
// Where each scene starts and how long it runs, keyed on the take's events.
const CUT = {
  today:    e => ({ from: 0.2, dur: 3.6 }),
  recipe:   e => ({ from: at(e, 'scroll') + 0.5, dur: at(e, 'addrecipe') - at(e, 'scroll') + 3.2, rate: 1.3 }),
  receipt:  e => ({ from: at(e, 'expense') - 0.5, dur: 5.3, rate: 1.2 }),
  settle:   e => ({ from: at(e, 'settle') - 0.4, dur: 2.7 }),
  movie:    e => ({ from: at(e, 'like') - 0.8, dur: 5.0, rate: 1.15 }),
  meals:    e => ({ from: at(e, 'weeklist') - 0.9, dur: 4.1, rate: 1.2 }),
  issue:    e => ({ from: 0.6, dur: 3.0 }),
  landlord: e => ({ from: at(e, 'open') + 10.5, dur: 3.2 }),
  findtime: e => ({ from: at(e, 'findtime') - 0.8, dur: 4.6, rate: 1.15 }),
};
function at(e, n) { const x = e.events.find(v => v.name === n); if (!x) throw new Error(`no ${n}`); return x.t; }
fs.mkdirSync(path.join(HERE, 'public/clips'), { recursive: true });
const scenes = story.scenes.map(s => {
  const mov = path.join(RAW, `${L}_${s.clip}.mov`); const ev = JSON.parse(fs.readFileSync(mov.replace('.mov', '.json')));
  const out = path.join(HERE, 'public/clips', `${L}_${s.clip}.mp4`);
  // Constant 30 fps, 886 wide, centre-cropped to 1920; a still tail is held.
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', mov, '-vf', 'fps=30,scale=886:-2:flags=lanczos,crop=886:1920,tpad=stop_mode=clone:stop_duration=4',
    '-c:v', 'libx264', '-crf', '12', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', '-an', out]);
  let { from, dur, rate = 1 } = CUT[s.clip](ev);
  if (s.clip === 'recipe') {
    // The page loads at its own pace: start on the first frame that shows it.
    const shown = +execFileSync('python3', [path.join(HERE, 'pagein.py'), out, String(at(ev, 'site'))]).toString().trim();
    const end = from + dur; from = shown + 0.15; dur = end - from;
  }
  // Times on screen are source times over the rate.
  const touches = ev.events.filter(v => v.x !== undefined && v.t >= from && v.t <= from + dur)
    .map(v => ({ t: +((v.t - from) / rate).toFixed(2), x: v.x, y: v.y, to: v.to, dur: v.dur ? v.dur / rate : undefined }));
  return { ...s, clip: `${L}_${s.clip}.mp4`, from: +Math.max(0, from).toFixed(2), dur: +(dur / rate).toFixed(2), rate, touches };
});
const props = { lang: L, scenes, end: story.end };
fs.mkdirSync(path.join(HERE, 'out'), { recursive: true });
fs.writeFileSync(path.join(HERE, 'out', `props-${L}.json`), JSON.stringify(props, null, 1));
const silent = path.join(HERE, 'out', `story-${L}-silent.mp4`);
execFileSync('npx', ['remotion', 'render', 'src/index.ts', 'Story', silent, `--props=${path.join(HERE, 'out', `props-${L}.json`)}`,
  '--codec=h264', '--crf=16', '--log=error'], { cwd: HERE, stdio: 'inherit' });
const total = +execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', silent]).toString().trim();
// A soft generated pad, the same family as the 2.1 previews: nothing to license.
const aud = `aevalsrc='0.05*sin(2*PI*130.81*t)+0.04*sin(2*PI*164.81*t)+0.04*sin(2*PI*196*t)+0.03*sin(2*PI*246.94*t)+0.025*sin(2*PI*293.66*t)':s=48000:d=${total},tremolo=f=0.15:d=0.5,lowpass=f=900,afade=t=in:d=2,afade=t=out:st=${(total - 2.5).toFixed(2)}:d=2.5,aformat=channel_layouts=stereo`;
const final = path.join(HERE, 'out', `story-${L}.mp4`);
execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', silent, '-f', 'lavfi', '-i', aud, '-map', '0:v', '-map', '1:a',
  '-c:v', 'libx264', '-profile:v', 'high', '-level', '4.2', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p', '-r', '30', '-movflags', '+faststart',
  '-c:a', 'aac', '-b:a', '128k', '-ar', '48000', '-ac', '2', '-t', String(total), final]);
console.log(final, total + 's');
