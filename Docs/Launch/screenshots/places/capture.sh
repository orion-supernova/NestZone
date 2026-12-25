#!/bin/zsh
# capture.sh <en|tr|sv> [names]: the 2.3 screens from the demo houses, full size,
# into $WORK/raw3/<lang>_<name>.png. Refresh the houses first (demo:purge/seed).
S=${WORK:-/tmp/nz-media}; U=239DF118-3D9D-4EFE-A5F9-7DA1F9A02F24; I=~/Library/Python/3.9/bin/idb; L=$1; shift; W="$*"; mkdir -p $S/raw3
case $L in
 en) H="Our Place"; P=Emma; LOC=en_US; V=Visit;;
 tr) H="Bizim Ev"; P=Elif; LOC=tr_TR; V="Yanına";;
 sv) H="Hemma hos oss"; P=Sara; LOC=sv_SE; V=Häls;;
esac
xcrun simctl ui $U appearance light
xcrun simctl status_bar $U override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName ""
go(){ w=$1; shift; xcrun simctl launch --terminate-running-process $U com.walhallaa.NestZone -screenshotPersona $P -storeDemo 1 -AppleLanguages "($L)" -AppleLocale $LOC -appTheme paper -appLanguage $L "$@" >/dev/null
  # A busy Mac launches slowly: wait for the screen to be there, then settle.
  for k in {1..25}; do n=$($I ui describe-all --udid $U 2>/dev/null | grep -o AXLabel | wc -l); [ $n -gt 11 ] && break; sleep 1.5; done; sleep $w; }
# Never keep a picture that names the real account.
shot(){ if $I ui describe-all --udid $U 2>/dev/null | grep -q "Murat"; then echo "REAL NAME in $1, not kept"; rm -f $S/raw3/${L}_$1.png; return; fi
  xcrun simctl io $U screenshot $S/raw3/${L}_$1.png >/dev/null 2>&1; }
want(){ [ -z "$W" ] || [[ " $W " == *" $1 "* ]]; }
at(){ $I ui describe-all --udid $U 2>/dev/null | python3 -c "
import json,sys
for e in json.load(sys.stdin):
    if (e.get('AXLabel') or '').startswith(sys.argv[1]) and e.get('type')=='Button':
        f=e['frame'];print(int(f['x']+f['width']/2),int(f['y']+f['height']/2));break" "$1"; }
want home && { go 12 -switchHome "$H"; P1=$(at "$H"); [ -n "$P1" ] && $I ui tap --udid $U ${=P1}; sleep 4; }
# The first launch after an install drops its arguments: spend it.
want today && go 1
want today && { go 8 -nestieLookGrowth ${G:-0.86} -nestieLookDate 2026-12-16T21:30; shot today; }
want room && { go 8 -nestieLookGrowth ${G:-0.86} -nestieLookDate 2026-12-16T10:30; $I ui tap --udid $U ${=$(at $V)}; sleep 4; shot room; }
want tasks && { go 6 -openTab lists -appTabSegments tasks; shot tasks; }
want shopping && { go 6 -openTab lists -appTabSegments shopping; shot shopping; }
want meals && { go 6 -openTab plans -appTabSegments recipes; shot meals; }
want recipe && { go 11 -openRecipe first; shot recipe; }
want movies && { go 6 -openTab plans -appTabSegments movies; shot movies; }
want swipe && { go 14 -openMovieNight 1; shot swipe; }
want money && { go 6 -openTab house -appTabSegments finance; shot money; }
want notes && { go 6 -openTab house -appTabSegments notes; shot notes; }
want problems && { go 6 -openTab house -appTabSegments maintenance; shot problems; }
want agenda && { go 7 -openTab plans -appTabSegments calendar -calendarMode agenda; shot agenda; }
want chat && { go 11 -openConversation first; shot chat; }
xcrun simctl terminate $U com.walhallaa.NestZone 2>/dev/null; true
