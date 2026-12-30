#!/bin/bash
# seal.sh FOLDER: packs what a build made so that only the holder of the key can open it.
# seal.sh open KEY FOLDER OUT: opens it. The key is never in here; tools/seal.pem only locks.
set -euo pipefail
if [ "$1" = open ]; then
  mkdir -p "$4"
  cat "$3"/sealed.* | openssl cms -decrypt -binary -inform DER -inkey "$2" | tar -xzf - -C "$4"
  exit
fi
cd "$(dirname "$0")/.."
mkdir -p "$1" build/screens
rm -f "$1"/*
[ ! -f build/tests.log ] || tail -c 400000 build/tests.log > build/screens/tests.txt
[ ! -f build/compile.log ] || tail -c 400000 build/compile.log > build/screens/compile-all.txt
list=(screens); [ ! -f build/Tsugi.ipa ] || list+=(Tsugi.ipa)
tar -czf - -C build "${list[@]}" | openssl cms -encrypt -aes-256-cbc -binary -outform DER -out build/sealed.der tools/seal.pem
split -b 90m build/sealed.der "$1/sealed."
rm build/sealed.der
