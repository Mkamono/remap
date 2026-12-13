#!/bin/sh
set -eu
cd "$(dirname "$0")"
bash scripts/build-app.sh .
