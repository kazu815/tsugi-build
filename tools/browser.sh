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
  # A walk through the browser, filmed, that also opens the signing screen and comes back.
  python3 shield/bench/server.py 8099 >/dev/null 2>&1 & server=$!
  t 420 xcodebuild test-without-building -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
    -derivedDataPath build/dd -only-testing:TsugiTests/SidewaysTests -only-testing:TsugiTests/SplitTests -only-testing:TsugiTests/OrderTests >build/tests.log 2>&1; sides=$?
  for f in /tmp/tsugi-shots/*.png; do sips -Z 1500 -s format jpeg -s formatOptions 85 "$f" --out "build/screens/$(basename "$f" .png).jpg" >/dev/null; done
  grep -E "Test Case.*(passed|failed)|error:" build/tests.log | cut -c1-300
  xcrun simctl io "$udid" recordVideo --codec h264 --force build/screens/walk.mp4 & film=$!
  t 520 xcodebuild test-without-building -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
    -derivedDataPath build/dd -only-testing:TsugiTests/WalkTests -only-testing:TsugiTests/SkinTests >build/tests.log 2>&1; ok=$?
  for f in /tmp/tsugi-shots/{skin,turn}-*.png; do sips -Z 1500 -s format jpeg -s formatOptions 85 "$f" --out "build/screens/$(basename "$f" .png).jpg" >/dev/null; done
  kill -INT $film; wait $film; kill $server
  t 60 avconvert --source build/screens/walk.mp4 --output build/screens/walk.m4v --preset Preset1920x1080 --replace >/dev/null 2>&1 && rm build/screens/walk.mp4
  grep -E "Test Case.*(passed|failed)|error:" build/tests.log | cut -c1-300
  t 150 xcodebuild test-without-building -project ios/Tsugi.xcodeproj -scheme Tsugi -destination "id=$udid" \
    -derivedDataPath build/dd -only-testing:TsugiTests/RingTests/test2SpinningStartsItOnce >build/tests.log 2>&1 || ok=1
  grep -E "Test Case.*(passed|failed)|error:" build/tests.log | cut -c1-300
  exit $((ok | sides))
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
