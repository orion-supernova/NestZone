#!/usr/bin/env python3
"""record.py L scene [scene ...]: record one take per scene while driving the app.
Landlord links (issueShares:create in each demo house) come from LANDLORD_EN/TR/SV.
Writes vraw2/<L>_<scene>.mov and vraw2/<L>_<scene>.json (event times in seconds
from the recording's first moment, taps in points)."""
import json, os, subprocess, sys, time, signal
S=os.environ.get('WORK','/tmp/nz-media')  # the helpers (ui.py, unvote.mjs) and vraw2/ live here; SIM='239DF118-3D9D-4EFE-A5F9-7DA1F9A02F24'; APP='com.walhallaa.NestZone'
IDB=['/Users/muratcankoc/Library/Python/3.9/bin/idb']; U=['--udid',SIM]
L=sys.argv[1]
CFG={'en':dict(P='Emma',LOC='en_US',SITE='The Weeknight Table',EXP='Saturday big shop',SET='Settle up',FT='Find a time',WL="This week's list",TK=os.environ.get('LANDLORD_EN',''),EXPT='Expenses'),
     'tr':dict(P='Elif',LOC='tr_TR',SITE='Akşam Sofrası',EXP='Cumartesi büyük alışveriş',SET='Hesaplaş',FT='Uygun bir zaman bul',WL='Bu haftanın listesi',TK=os.environ.get('LANDLORD_TR',''),EXPT='Harcamalar'),
     'sv':dict(P='Sara',LOC='sv_SE',SITE='Vardagsbordet',EXP='Storhandling lördag',SET='Gör upp',FT='Hitta en tid',WL='Veckans lista',TK=os.environ.get('LANDLORD_SV',''),EXPT='Utgifter')}[L]
os.makedirs(S+'/vraw2',exist_ok=True)
def els():
    return json.loads(subprocess.run(IDB+['ui','describe-all']+U,capture_output=True,text=True).stdout)
def find(label):
    for _ in range(8):
        for e in els():
            if label.lower() in (e.get('AXLabel') or '').lower():
                f=e['frame']; return int(f['x']+f['width']/2), int(f['y']+f['height']/2)
        time.sleep(0.5)
    return None
class Take:
    def __init__(s,name): s.name=name; s.ev=[]
    def start(s, args, wait):
        subprocess.run(['xcrun','simctl','terminate',SIM,APP],capture_output=True)
        subprocess.run(['xcrun','simctl','status_bar',SIM,'override','--time','9:41','--batteryState','charged','--batteryLevel','100','--cellularBars','4','--wifiBars','3','--operatorName',''],capture_output=True)
        s.out=f"{S}/vraw2/{L}_{s.name}.mov"
        if args is not None:
            subprocess.run(['xcrun','simctl','launch',SIM,APP,'-screenshotPersona',CFG['P'],'-storeDemo','1','-AppleLanguages',f'({L})','-AppleLocale',CFG['LOC'],'-appTheme','basic','-appLanguage',L]+args,capture_output=True)
        time.sleep(wait)
        s.rec=subprocess.Popen(['xcrun','simctl','io',SIM,'recordVideo','--codec','h264','--force',s.out],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        time.sleep(1.2); s.t0=time.time()
    def now(s): return round(time.time()-s.t0,2)
    def mark(s,name): s.ev.append(dict(name=name,t=s.now()))
    def tap(s,x,y,name='tap'):
        s.ev.append(dict(name=name,t=s.now(),x=x,y=y)); subprocess.run(IDB+['ui','tap',str(x),str(y)]+U,capture_output=True)
    def tapl(s,label,name=None):
        p=find(label)
        if not p: print('NOT FOUND',label); return
        s.tap(p[0],p[1],name or label)
    def swipe(s,x1,y1,x2,y2,d=0.4,name='swipe'):
        s.ev.append(dict(name=name,t=s.now(),x=x1,y=y1,to=[x2,y2],dur=d)); subprocess.run(IDB+['ui','swipe',str(x1),str(y1),str(x2),str(y2),'--duration',str(d)]+U,capture_output=True)
    def wait(s,sec): time.sleep(sec)
    def stop(s,tail=1.0):
        time.sleep(tail); s.rec.send_signal(signal.SIGINT); s.rec.wait()
        json.dump(dict(events=s.ev,total=s.now()),open(s.out.replace('.mov','.json'),'w'),indent=1); print(s.out, s.ev)

def today():
    t=Take('today'); t.start([],14); t.wait(1.5); t.swipe(200,640,200,330,1.6,'scroll'); t.wait(1.2); t.swipe(200,640,200,380,1.4,'scroll'); t.stop(1.5)
def recipe():
    t=Take('recipe'); t.start(['-openTab','plans','-appTabSegments','tasks,recipes,finance'],14); t.wait(0.8)
    t.tap(307,84,'add'); t.wait(1.0); t.tap(261,135,'find'); t.wait(1.8); t.tapl(CFG['SITE'],'site'); t.wait(3.0)
    t.swipe(200,600,200,380,0.9,'scroll'); t.wait(1.2); t.tap(255,804,'addrecipe'); t.wait(3.8); t.stop(0.8)
def receipt():
    t=Take('receipt'); t.start(['-openTab','house','-appTabSegments','tasks,calendar,finance'],14); t.wait(0.6)
    t.tapl(CFG['EXPT'],'expenses'); t.wait(1.4); t.tapl(CFG['EXP'],'expense'); t.wait(2.4)
    t.swipe(200,700,200,380,1.8,'scroll'); t.wait(1.0); t.swipe(200,700,200,450,1.6,'scroll'); t.stop(1.2)
def settle():
    t=Take('settle'); t.start(['-openTab','house','-appTabSegments','tasks,calendar,finance'],14); t.wait(0.8)
    t.tapl(CFG['SET'],'settle'); t.wait(3.0); t.stop(0.8)
def movie():
    subprocess.run(['node','unvote.mjs',L],cwd=S,capture_output=True)
    t=Take('movie'); t.start(['-openMovieNight','1'],22); t.wait(1.2)
    t.swipe(140,420,390,400,0.45,'like'); t.wait(4.8); t.stop(0.6)
def meals():
    t=Take('meals'); t.start(['-openTab','plans','-appTabSegments','tasks,recipes,finance'],14); t.wait(1.0)
    t.tapl(CFG['WL'],'weeklist'); t.wait(2.2); t.swipe(200,650,200,350,1.4,'scroll'); t.stop(1.2)
def issue():
    t=Take('issue'); t.start(['-openIssue','first'],18); t.wait(1.2); t.swipe(200,650,200,380,1.5,'scroll'); t.stop(1.2)
def landlord():
    subprocess.run(['xcrun','simctl','terminate',SIM,'com.apple.mobilesafari'],capture_output=True)
    t=Take('landlord'); t.start(None,0.5)
    subprocess.run(['xcrun','simctl','openurl',SIM,f"https://nestzone.walhallaa.com/p/{CFG['TK']}"]); t.mark('open'); t.wait(12)
    t.swipe(200,650,200,420,1.4,'scroll'); t.stop(1.2)
    subprocess.run(['xcrun','simctl','terminate',SIM,'com.apple.mobilesafari'],capture_output=True)
def findtime():
    t=Take('findtime'); t.start(['-calendarMode','week'],14); t.wait(1.0); t.tap(316,87,'plus'); t.wait(1.0); t.tapl(CFG['FT'],'findtime'); t.wait(5.0); t.stop(0.6)
def chores():
    t=Take('chores'); t.start(['-openTab','lists','-appTabSegments','tasks,calendar,finance'],14); t.wait(1.0); t.tap(39,87,'who'); t.wait(3.0); t.stop(0.6)
for sc in sys.argv[2:]: globals()[sc]()
subprocess.run(['xcrun','simctl','terminate',SIM,APP],capture_output=True)
