#!/bin/bash
# Saf yerleşim hesaplarının birim testleri (GUI gerektirmez).
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -module-name PencereBolTest \
  Sources/Yerlesim.swift Sources/Geometri.swift Tests/main.swift -o build/testler 2>&1 | grep -v warning || true
./build/testler
