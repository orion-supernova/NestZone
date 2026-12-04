#!/bin/zsh
# cap2.sh L [subjects]: full-res raw screens into scratchpad/raw2/<L>_<name>.png
S=${WORK:-/tmp/nz-media};  # ui.py, unvote.mjs and raw2/ live here; landlord links in LANDLORD_EN/TR/SV
 SIM=239DF118-3D9D-4EFE-A5F9-7DA1F9A02F24; APP=com.walhallaa.NestZone
L=$1; shift; SUBJ="$*"
case $L in
 en) H="Our Place"; P=Emma; LOC=en_US; SITE="The Weeknight Table"; EXP="Saturday big shop"; SET="Settle up"; FT="Find a time"; WL="This week's list"; WHO="Who's doing what"; EXPT="Expenses";;
 tr) H="Bizim Ev"; P=Elif; LOC=tr_TR; SITE="Akşam Sofrası"; EXP="Cumartesi büyük alışveriş"; SET="Hesaplaş"; FT="Uygun bir zaman bul"; WL="Bu haftanın listesi"; WHO="Kim ne yapıyor"; EXPT="Harcamalar";;
 sv) H="Hemma hos oss"; P=Sara; LOC=sv_SE; SITE="Vardagsbordet"; EXP="Storhandling lördag"; SET="Gör upp"; FT="Hitta en tid"; WL="Veckans lista"; WHO="Vem gör vad"; EXPT="Utgifter";;
esac
xcrun simctl status_bar $SIM override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName ""
go(){ w=$1; shift; xcrun simctl terminate $SIM $APP 2>/dev/null
  xcrun simctl launch $SIM $APP -screenshotPersona $P -storeDemo 1 -AppleLanguages "($L)" -AppleLocale $LOC -appTheme basic -appLanguage $L "$@" >/dev/null; sleep $w; }
shot(){ python3 $S/ui.py shot ${L}_$1 >/dev/null; }
ui(){ python3 $S/ui.py "$@" >/dev/null; }
want(){ [ -z "$SUBJ" ] || [[ " $SUBJ " == *" $1 "* ]]; }
if want home; then go 18 -switchHome "$H"; fi
if want today; then go 20; shot today; fi
if want web; then go 16 -openTab plans -appTabSegments "tasks,recipes,finance"; ui tapxy 307 84; sleep 1.2; ui tapxy 261 135; sleep 2.5; ui tap "$SITE"; sleep 5; shot web; fi
if want recipe; then go 22 -openRecipe first; shot recipe; fi
if want meals; then go 18 -openTab plans -appTabSegments "tasks,recipes,finance"; shot meals; ui tap "$WL"; sleep 3; shot weeklist; fi
if want exp; then go 18 -openTab house -appTabSegments "tasks,calendar,finance"; ui tap "$EXPT"; sleep 1.5; ui tap "$EXP"; sleep 3; shot exp; ui swipe 200 700 200 330 0.5; sleep 1.5; shot exp2; fi
if want settle; then go 18 -openTab house -appTabSegments "tasks,calendar,finance"; ui tap "$SET"; sleep 5; shot settle; fi
if want movie; then (cd $S && node unvote.mjs $L >/dev/null); go 26 -openMovieNight 1; shot mvcard; ui swipe 150 400 390 380 0.35; sleep 1.4; shot mvmatch; fi
if want issue; then go 22 -openIssue first; shot issue; fi
if want find; then go 18 -calendarMode week; shot week; ui tapxy 316 87; sleep 1.2; ui tap "$FT"; sleep 4; shot findtime; fi
if want chores; then go 18 -openTab lists -appTabSegments "tasks,calendar,finance"; shot tasks; ui tapxy 39 87; sleep 3; shot split; fi
if want landlord; then case $L in en) TK=$LANDLORD_EN;; tr) TK=$LANDLORD_TR;; sv) TK=$LANDLORD_SV;; esac
  xcrun simctl terminate $SIM com.apple.mobilesafari 2>/dev/null; xcrun simctl openurl $SIM "https://nestzone.walhallaa.com/p/$TK"; sleep 14; shot landlord; xcrun simctl terminate $SIM com.apple.mobilesafari; fi
if want chat; then go 22 -openConversation first; shot chat; fi
if want shop; then go 20 -openTab lists -appTabSegments "shopping,calendar,finance" -shoppingGroupedDemo 1; shot shopping; fi
xcrun simctl terminate $SIM $APP
