#!/bin/sh
# Copies the same files .github/workflows/pages.yml publishes into www/ (Capacitor webDir).
set -e
cd "$(dirname "$0")/.."
rm -rf www
mkdir -p www
cp index.html manifest.json sw.js www/
cp -r css js icons www/
