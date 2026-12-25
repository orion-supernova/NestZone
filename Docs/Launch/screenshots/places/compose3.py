#!/usr/bin/env python3
"""The 2.3 store screenshots: frame3.html + a spec per shot.
   compose3.py [lang ...] [--only NN,NN]   raws from $WORK/raw3/<lang>_<name>.png
   Writes ../<lang>_NN.png (1320 x 2868) and ../6.3/<lang>_NN.png (1206 x 2622)."""
import json, os, subprocess, sys, urllib.parse
HERE = os.path.dirname(os.path.abspath(__file__)); RAW = os.path.join(os.environ.get('WORK', '/tmp/nz-media'), 'raw3')
OUT = os.environ.get('OUT3', os.path.dirname(HERE))
CH = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
COPY = json.load(open(os.path.join(HERE, 'copy3.json')))
# The places' own colours (Design/Place/Place.swift): field, ground, ink.
P = dict(night=('#2A1F4E', '#FBE9E3', '#FFF6E9'), green=('#1C5747', '#FBE9E3', '#FFF6E9'), blue=('#2B4A9E', '#E4EBFA', '#FFFFFF'),
         red=('#C2391F', '#FFEFD2', '#FFF6E9'), honey=('#F2B632', '#FFF0CC', '#2A1730'), plum=('#6B2852', '#F8E3EC', '#FFF1F6'))
SHOTS = {'01': ('night', 'today'), '02': ('green', 'room'), '03': ('blue', 'tasks'), '04': ('red', 'meals'), '05': ('plum', 'movies'),
         '06': ('honey', 'money'), '07': ('blue', 'notes'), '08': ('red', 'shopping'), '09': ('green', 'agenda'), '10': ('blue', 'problems')}

def render(l, n):
    place, name = SHOTS[n]; c = COPY[l][n]; f, g, i = P[place]
    img = 'file://' + os.path.join(RAW, f'{l}_{name}.png')
    s = dict(t=c['t'], s=c['s'], size=c.get('size'), field=f, ground=g, ink=i, phones=[dict(img=img, x=115, y=690, w=1090)])
    out = os.path.join(OUT, f'{l}_{n}.png')
    url = 'file://' + os.path.join(HERE, 'frame3.html') + '#spec=' + urllib.parse.quote(json.dumps(s), safe='')
    subprocess.run([CH, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--force-color-profile=srgb', '--window-size=1320,2868',
                    '--virtual-time-budget=5000', '--screenshot=' + out, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
    os.makedirs(os.path.join(OUT, '6.3'), exist_ok=True)
    subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-i', out, '-vf', 'scale=1206:2622:flags=lanczos', os.path.join(OUT, '6.3', f'{l}_{n}.png')])

if __name__ == '__main__':
    args = sys.argv[1:]; only = None
    if '--only' in args:
        i = args.index('--only'); only = args[i + 1].split(','); args = args[:i] + args[i + 2:]
    for l in args or ['en', 'tr', 'sv']:
        for n in SHOTS:
            if not only or n in only: render(l, n)
