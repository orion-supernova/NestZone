#!/usr/bin/env python3
"""The 2.1 story screenshots: frame/frame2.html + a spec per shot.
   compose2.py [lang ...] [--only NN,NN]   raws come from $RAW2 (<lang>_<name>.png)
   Writes ../<lang>_NN.png (1320 x 2868) and ../6.3/<lang>_NN.png (1206 x 2622)."""
import json, os, subprocess, sys, urllib.parse
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.environ.get('OUT2', os.path.dirname(HERE))
RAW = os.environ.get('RAW2', os.path.join(HERE, 'raw'))
CH = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
COPY = json.load(open(os.path.join(HERE, 'copy.json')))

# Accent per story: [glow, hi1, hi2, ring]
TONE = {
  'violet': ['rgba(124,58,237,.55)', '#c4b5fd', '#f0abfc', 'rgba(167,139,250,.6)'],
  'warm':   ['rgba(234,88,12,.45)',  '#fdba74', '#fb7185', 'rgba(251,146,60,.6)'],
  'green':  ['rgba(16,185,129,.42)', '#6ee7b7', '#a7f3d0', 'rgba(52,211,153,.6)'],
  'pink':   ['rgba(236,72,153,.45)', '#f9a8d4', '#fda4af', 'rgba(244,114,182,.6)'],
  'amber':  ['rgba(245,158,11,.42)', '#fcd34d', '#fdba74', 'rgba(251,191,36,.6)'],
  'blue':   ['rgba(59,130,246,.45)', '#93c5fd', '#c4b5fd', 'rgba(96,165,250,.6)'],
  'teal':   ['rgba(20,184,166,.42)', '#5eead4', '#c4b5fd', 'rgba(45,212,191,.6)'],
}

def img(l, n): return 'file://' + os.path.join(RAW, f'{l}_{n}.png')

def duo(l, a, b, y=820, w=760, lift=140):
    return [dict(img=img(l, a), x=-6, y=y, w=w, rot=-4, z=1),
            dict(img=img(l, b), x=1320 - w + 6, y=y + lift, w=w, rot=4, z=2)]

def single(l, a, y=800, w=1010):
    return [dict(img=img(l, a), x=(1320 - w) // 2, y=y, w=w, z=1)]

def spec(l, n):
    c = COPY[l][n]
    base = dict(t=c['t'], s=c.get('s', ''), kick=c.get('k', ''))
    tone, body = {
      '01': ('violet', dict(phones=[dict(img=img(l, 'meals'), x=-80, y=1060, w=700, rot=-8, z=1),
                                     dict(img=img(l, 'mvmatch'), x=700, y=1060, w=700, rot=8, z=1),
                                     dict(img=img(l, 'today'), x=245, y=880, w=830, z=3)],
                            chips=c.get('chips'), chipsY=2440)),
      '02': ('warm', dict(phones=duo(l, 'web', 'recipe'), badge=dict(text=c.get('badge',''), x=c.get('bx', 330), y=2470, rot=-3))),
      '03': ('green', dict(phones=single(l, 'exp'),
                           callout=dict(img=img(l, 'exp2'), crop=[40, 280, 1126, 690], x=150, y=2190, w=1020, rot=-2))),
      '04': ('green', dict(phones=single(l, 'settle'),
                           callout=dict(img=img(l, 'settle'), crop=[50, 900, 1106, 720], x=120, y=2150, w=1080, rot=-2))),
      '05': ('pink', dict(phones=duo(l, 'mvcard', 'mvmatch'), badge=dict(text=c.get('badge',''), x=c.get('bx', 300), y=2470, rot=-3))),
      '06': ('warm', dict(phones=duo(l, 'meals', 'weeklist'))),
      '07': ('amber', dict(phones=duo(l, 'issue', 'landlord'), badge=dict(text=c.get('badge',''), x=c.get('bx', 330), y=2470, rot=-3))),
      '08': ('blue', dict(phones=duo(l, 'week', 'findtime'))),
      '09': ('teal', dict(phones=duo(l, 'tasks', 'split'))),
      '10': ('violet', dict(phones=duo(l, 'shopping', 'chat'))),
    }[n]
    g, h1, h2, ring = TONE[tone]
    return {**base, **body, 'glow': g, 'hi': [h1, h2], 'ring': ring, 'accent': h1}

def render(l, n):
    s = spec(l, n)
    out = os.path.join(OUT, f'{l}_{n}.png')
    url = 'file://' + os.path.join(os.path.dirname(HERE), 'frame', 'frame2.html') + '#spec=' + urllib.parse.quote(json.dumps(s), safe='')
    subprocess.run([CH, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-color-profile=srgb',
                    '--window-size=1320,2868', '--virtual-time-budget=5000', '--screenshot=' + out, url],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
    os.makedirs(os.path.join(OUT, '6.3'), exist_ok=True)
    subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-i', out, '-vf', 'scale=1206:2622:flags=lanczos',
                    os.path.join(OUT, '6.3', f'{l}_{n}.png')])
    print(out)

if __name__ == '__main__':
    args = sys.argv[1:]; only = None
    if '--only' in args:
        i = args.index('--only'); only = args[i + 1].split(','); args = args[:i] + args[i + 2:]
    for l in args or ['en', 'tr', 'sv']:
        for n in sorted(COPY[l]):
            if only and n not in only: continue
            render(l, n)
