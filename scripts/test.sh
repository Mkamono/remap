#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
swiftc src/Config.swift src/Engine.swift src/Wheel.swift src/MacOS.swift tests/main.swift -o dist/tests
dist/tests
