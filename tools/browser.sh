#!/bin/bash
# browser.sh compile | bench | screens NAME...: the browser's part of the work on the Mac.  (Looked over for 2.2.)
set -uo pipefail
cd "$(dirname "$0")/.."
t() { perl -e 'alarm shift; exec @ARGV' "$@"; }
say() { echo "[$(date +%T)] $*"; }
app=build/dd/Build/Products/Release-iphonesimulator/Tsugi.app id=com.kazu815.renewer
mkdir -p build/screens
if [ "$1" = compile ]; then
  # Everything the compiler has to say, once each.
  xcodebuild build-for-testing -project ios/Tsugi.xcodeproj -scheme Tsugi -configuration Release -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd CODE_SIGN_IDENTITY=- >build/compile.log 2>&1; ok=$?
  grep -E '(error|warning):' build/compile.log | sed "s#$PWD/##" | sort -u | head -150
  [ $ok = 0 ] || tail -25 build/compile.log
  exit $ok
fi
# Watches over the machine: what takes memory and time goes to load.txt, and an app that takes too
# much is looked into and ended before it takes the machine with it.
(set +e; while :; do
  echo "== $(date +%T) $(sysctl -n vm.swapusage | cut -d' ' -f4-7) load $(sysctl -n vm.loadavg)"; ps -axro %cpu,rss,time,comm | awk 'NR<14 || /Tsugi.app\/Tsugi/' | sed 's#/.*/##'
  ps -axo pid,rss,comm | awk '/Tsugi.app\/Tsugi/ {print $1, $2}' | while read -r p m; do
    [ "$m" -gt 1800000 ] && { echo "TOO MUCH: $m"; t 20 sample "$p" 1 -file "build/screens/heavy-$(date +%s).txt" >/dev/null 2>&1; kill -9 "$p"; }; done
  # One that stands quite still during a test is looked into as well, up to four times.
  n=$(ps -axo time,comm | awk '/Tsugi.app\/Tsugi/ {sub(/\..*/, "", $1); print $1; exit}'); p=$(pgrep -f 'Tsugi.app/Tsugi' | head -1)
  if [ -n "$n" ] && [ "$n" = "${was:-}" ] && [ "${looks:-0}" -lt 4 ]; then looks=$((${looks:-0}+1)); t 25 sample "$p" 2 -file "build/screens/still-$(date +%H%M%S).txt" >/dev/null 2>&1; fi; was=$n
  # What was ended at the start comes back during the tests.
  case "${WHAT:-}" in *'[let]'*) sleep 9; continue;; esac
  t 9 pkill -9 -x 'BackgroundShortcutRunner|apsd|photoanalysisd|mediaanalysisd|suggestd|searchd|duetexpertd|biomed|cloudd'; t 5 sudo pkill -9 -x diagnosticd
  sleep 9; done) >>build/screens/load.txt 2>&1 & guard=$!
# What there is goes out every minute, so that it can be followed from afar.
(while sleep 45; do cp /tmp/tsugi-shots/*.txt build/screens/ 2>/dev/null; tools/save.sh; done) >/dev/null 2>&1 & saver=$!
trap 'kill $guard $saver 2>/dev/null' EXIT
udid=
case "$*" in *PhoneTests*)
  # The one the person has, made here if the Mac doesn't come with it.
  udid=$(xcrun simctl list devices available | grep -E '^ *iPhone 15 \(' | tail -1 | grep -oE '[0-9A-F-]{36}')
  [ -n "$udid" ] || udid=$(xcrun simctl create 'iPhone 15' 'iPhone 15' 2>/dev/null)
  [ -n "$udid" ] || udid=$(xcrun simctl list devices available | grep -F 'iPhone' | head -1 | grep -oE '[0-9A-F-]{36}');; esac
[ -n "$udid" ] || udid=$(xcrun simctl list devices available | grep -F 'iPad (A' | head -1 | grep -oE '[0-9A-F-]{36}')
[ -n "$udid" ] || udid=$(xcrun simctl list devices available | grep -F 'iPad' | head -1 | grep -oE '[0-9A-F-]{36}')
if ! xcrun simctl list devices booted | grep -q "$udid"; then
  # The simulated iPad starts some hundred services at once, on three cores. What the Mac does
  # besides is put off, and services no test needs are ended, until things have calmed down.
  sudo mdutil -a -i off >/dev/null 2>&1; sudo launchctl bootout system/com.apple.softwareupdated 2>/dev/null
  # What building leaves behind takes the memory the simulated iPad needs.
  pkill -9 -x SWBBuildService; pkill -9 -x XCBBuildService; pkill -9 -f sourcekitd; pkill -9 -x swift-frontend
  say boot
  # With [let] those that draw widgets and wallpapers, and what no test needs, aren't started at all.
  root=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys; print(max((r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable")), key=lambda r: r["version"])["runtimeRoot"])' 2>/dev/null)
  jobs_off=; case "${WHAT:-}" in *'[let]'*) python3 tools/quiet.py "$root" > build/screens/quiet.txt 2>&1; jobs_off=$(grep '^--disabledJob=' build/screens/quiet.txt); say "not started: $(echo "$jobs_off" | wc -l)";; esac
  # shellcheck disable=SC2086
  t 60 xcrun simctl boot "$udid" $jobs_off
  # With [let] nothing is ended: what was ended came back at once, and that may have cost more.
  case "${WHAT:-}" in *'[let]'*) t 480 xcrun simctl bootstatus "$udid" >/dev/null; say "started";
    for i in $(seq 36); do sleep 10; n=$(sysctl -n vm.loadavg | awk '{print int($2)}'); [ $((i % 3)) = 0 ] && say "load $n"; [ "$n" -lt 14 ] && break; done;; *)
  for i in $(seq 30); do
    sleep 5
    # One look at all processes for all names: a look for each took longer than what it ended.
    t 20 pkill -9 -x 'maild|homed|sharingd|ScreenTimeAgent|photoanalysisd|mediaanalysisd|photolibraryd|healthd|assistantd|siriknowledged|siriactionsd|suggestd|searchd|spotlightknowledged|corespotlightd|duetexpertd|biomed|biomesyncd|intelligenceplatformd|intelligencecontextd|modelcatalogd|generativeexperiencesd|modelmanagerd|knowledgeconstructiond|proactived|newsd|weatherd|stocksd|remindd|calaccessd|dataaccessd|contactsd|passd|wcd|nanoregistryd|cloudd|bird|itunesstored|appstored|storekitd|translationd|routined|navd|findmydeviced|searchpartyd|gamed|familycircled|financed|tipsd|DockFolderViewService|amsengagementd|contactsd|NewsScoringService|BackgroundShortcutRunner|apsd|axassetsd' 2>/dev/null
    # It gathers what all of them write down, and takes the most of all; it comes back when asked.
    sudo pkill -9 -x diagnosticd 2>/dev/null
    n=$(sysctl -n vm.loadavg | awk '{print int($2)}'); say "load $n"
    [ $i -gt 8 ] && [ "$n" -lt 12 ] && break
  done;; esac
  t 90 xcrun simctl bootstatus "$udid" >/dev/null; say up; tools/save.sh
  t 20 xcrun simctl status_bar "$udid" override --time 9:41
fi
if [ "$1" = probe ]; then
  # Only looks at how the app is doing by itself, a little at a time.
  python3 shield/bench/server.py 8099 >/dev/null 2>&1 & server=$!
  say booted; tools/save.sh
  t 60 xcrun simctl install "$udid" "$app"; say installed; tools/save.sh
  for args in "-demo home" "-demo browser -show start" "-demo browser -show page" "-demo browser -show film" "-demo browser -show rail"; do
    n=$(echo "$args" | sed 's/.* //'); say "$args"; t 20 xcrun simctl terminate "$udid" $id 2>/dev/null
    t 40 xcrun simctl launch "$udid" $id $args; sleep 8
    p=$(pgrep -f 'Tsugi.app/Tsugi' | head -1); [ -n "$p" ] && t 20 sample "$p" 2 -file "build/screens/sample-$n.txt" >/dev/null 2>&1
    t 20 xcrun simctl io "$udid" screenshot "build/screens/probe-$n.png" >/dev/null 2>&1; sips -Z 1300 -s format jpeg "build/screens/probe-$n.png" --out "build/screens/probe-$n.jpg" >/dev/null; rm -f "build/screens/probe-$n.png"
    cp ~/Library/Logs/DiagnosticReports/Tsugi*.ips build/screens/ 2>/dev/null; tools/save.sh
  done
  kill $server; exit 0
fi
if [ "$1" = bench ]; then
  ONLY=${2:-} python3 shield/bench/server.py 8099 >build/screens/bench.txt 2>build/server.log & server=$!
  say bench
  t 760 xcodebuild test-without-building -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
    -derivedDataPath build/dd -only-testing:TsugiTests/BenchTests >build/tests.log 2>&1; ok=$?
  say "bench ended with $ok"
  grep -E "Test Case.*(passed|failed)|error:" build/tests.log | cut -c1-300
  cat build/screens/bench.txt; tail -5 build/server.log
  t 20 xcrun simctl io "$udid" screenshot build/screens/bench-end.png 2>/dev/null
  kill $server
  exit $ok
fi
if [ "$1" = film ]; then
  # Test by test, each with its own time, and what there is goes out after each: when the whole
  # machine stops, which has happened, only the test at hand is lost, and it is clear which one.
  python3 shield/bench/server.py 8099 >/dev/null 2>&1 & server=$!
  bad=0; shift
  [ $# -gt 0 ] || set -- OrderTests:120 AwayTests:120 SplitTests/test1DragATabBeside:150 SplitTests/test2DragALinkBeside:120 SplitTests/test3FourAndTheSameSiteTwice:120 \
    SplitTests/test4Tapping:120 SplitTests/test5TheColumn:180 SidewaysTests/test1Sideways:300 SidewaysTests/test2Turning:120 SidewaysTests/test3Windows:240 SidewaysTests/test4Upload:120 \
    WalkTests:240 RingTests/test2SpinningStartsItOnce:150 SkinTests/test3Choosing:90 SkinTests/test1Looks:300 SkinTests/test2Turns:180
  for one in "$@"; do
    name=${one%%:*}; say "$name"; echo "$(date +%T) $name" >> build/screens/order.txt; tools/save.sh
    case $name in SkinTests/test2*) xcrun simctl io "$udid" recordVideo --codec h264 --force build/screens/turns.mp4 & film=$!;; esac
    t "${one#*:}" xcodebuild test-without-building -collect-test-diagnostics never -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
      -derivedDataPath build/dd $(for n in ${name//+/ }; do echo "-only-testing:TsugiTests/$n"; done) >build/tests.log 2>&1 || { bad=1; echo "  $name didn't pass"; tail -c 60000 build/tests.log > "build/screens/$(echo "${name//\//-}" | cut -c1-60).log"; }
    [ -z "${film:-}" ] || { kill -INT $film; sleep 4; kill -9 $film 2>/dev/null; film=; }
    grep -E "Test Case.*(passed|failed)|error:|crash" build/tests.log | cut -c1-300 | sort -u
    # What a test only notes down, for a person to read.
    grep -E "^(glass|row|panel|cards|heads|address|note) " build/tests.log | cut -c1-600
    for f in /tmp/tsugi-shots/*.png; do [ -f "$f" ] && sips -Z 1500 -s format jpeg -s formatOptions 85 "$f" --out "build/screens/$(basename "$f" .png).jpg" >/dev/null && rm "$f"; done
    cp /tmp/tsugi-shots/*.txt build/screens/ 2>/dev/null
    cp ~/Library/Logs/DiagnosticReports/Tsugi*.ips build/screens/ 2>/dev/null
  done
  kill $server; tools/save.sh
  exit $bad
fi
shift
python3 shield/bench/server.py 8099 >/dev/null 2>&1 & trap "kill $! $guard $saver" EXIT
say install; t 60 xcrun simctl install "$udid" "$app"
for one in "$@"; do
  name=${one%%:*}; wait=${one#*:}
  say "$name"
  t 20 xcrun simctl terminate "$udid" $id 2>/dev/null
  t 40 xcrun simctl launch "$udid" $id -demo browser -show "$name" >/dev/null || echo "$name: no start"
  case $name in film-*) xcrun simctl io "$udid" recordVideo --codec h264 --force "build/screens/$name.mp4" & film=$!;; esac
  sleep "$wait"
  case $name in film-*) kill -INT $film; sleep 3;; esac
  t 20 xcrun simctl io "$udid" screenshot "build/screens/$name.png" 2>/dev/null
  pgrep -f 'Tsugi.app/Tsugi' >/dev/null || { echo "$name: the app has ended"; cp ~/Library/Logs/DiagnosticReports/Tsugi*.ips build/screens/ 2>/dev/null; }
done
(cd build/screens && for f in *.png; do sips -Z 1500 -s format jpeg -s formatOptions 86 "$f" --out "${f%.png}.jpg" >/dev/null && rm "$f"; done)
exit 0
