#!/bin/bash
# browser.sh compile | bench | screens NAME...: the browser's part of the work on the Mac.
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
udid=$(xcrun simctl list devices available | grep -F 'iPad (A' | head -1 | grep -oE '[0-9A-F-]{36}')
[ -n "$udid" ] || udid=$(xcrun simctl list devices available | grep -F 'iPad' | head -1 | grep -oE '[0-9A-F-]{36}')
if ! xcrun simctl list devices booted | grep -q "$udid"; then
  say boot; t 30 xcrun simctl boot "$udid"; t 150 xcrun simctl bootstatus "$udid" >/dev/null
  t 20 xcrun simctl status_bar "$udid" override --time 9:41
fi
if [ "$1" = bench ]; then
  ONLY=${2:-} python3 shield/bench/server.py 8099 >build/screens/bench.txt 2>build/server.log & server=$!
  say bench
  t 560 xcodebuild test-without-building -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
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
  [ $# -gt 0 ] || set -- OrderTests:120 SplitTests/test1DragATabBeside:150 SplitTests/test2DragALinkBeside:120 SplitTests/test3FourAndTheSameSiteTwice:120 \
    SplitTests/test4Tapping:120 SplitTests/test5TheColumn:180 SidewaysTests/test1Sideways:300 SidewaysTests/test2Turning:120 SidewaysTests/test3Windows:240 SidewaysTests/test4Upload:120 \
    WalkTests:240 RingTests/test2SpinningStartsItOnce:150 SkinTests/test3Choosing:90 SkinTests/test1Looks:300 SkinTests/test2Turns:180
  for one in "$@"; do
    name=${one%%:*}; say "$name"; echo "$(date +%T) $name" >> build/screens/order.txt; tools/save.sh
    case $name in SkinTests/test2*) xcrun simctl io "$udid" recordVideo --codec h264 --force build/screens/turns.mp4 & film=$!;; esac
    t "${one#*:}" xcodebuild test-without-building -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
      -derivedDataPath build/dd -only-testing:"TsugiTests/$name" >build/tests.log 2>&1 || { bad=1; echo "  $name didn't pass"; tail -c 60000 build/tests.log > "build/screens/${name//\//-}.log"; }
    [ -z "${film:-}" ] || { kill -INT $film; sleep 4; kill -9 $film 2>/dev/null; film=; }
    grep -E "Test Case.*(passed|failed)|error:|crash" build/tests.log | cut -c1-300 | sort -u
    for f in /tmp/tsugi-shots/*.png; do [ -f "$f" ] && sips -Z 1500 -s format jpeg -s formatOptions 85 "$f" --out "build/screens/$(basename "$f" .png).jpg" >/dev/null && rm "$f"; done
    cp ~/Library/Logs/DiagnosticReports/Tsugi*.ips build/screens/ 2>/dev/null
  done
  kill $server; tools/save.sh
  exit $bad
fi
shift
python3 shield/bench/server.py 8099 >/dev/null 2>&1 & trap "kill $!" EXIT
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
