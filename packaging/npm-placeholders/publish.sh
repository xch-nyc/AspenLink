#!/bin/sh
# Usage: ./publish.sh <6-digit npm one-time code>
set -e
cd "$(dirname "$0")"
for d in aspenlink aspenlink-sdk aspenlink-chia aspenlink-evm; do
  (cd "$d" && npm publish --access public --otp "$1")
done
