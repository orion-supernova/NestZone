#!/usr/bin/env python3
# pagein.py clip.mp4 start: first time (s) after start whose middle is the light recipe page
import sys, subprocess, tempfile, os, glob
from PIL import Image, ImageStat
clip, start = sys.argv[1], float(sys.argv[2])
d = tempfile.mkdtemp()
subprocess.run(['ffmpeg','-v','error','-ss',str(start),'-i',clip,'-t','8','-vf','fps=10,scale=100:-1',f'{d}/f%04d.png'])
for i, f in enumerate(sorted(glob.glob(f'{d}/f*.png'))):
    im = Image.open(f).convert('L'); w, h = im.size
    if ImageStat.Stat(im.crop((10, h*0.35, w-10, h*0.7))).mean[0] > 150:
        print(round(start + i / 10, 2)); break
else: print(start)
