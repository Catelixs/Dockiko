#!/bin/zsh
# Builds Dockiko and runs its self-test. The test uses its own folder and a test domain: your real Dock is never touched.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build
.build/debug/Dockiko --self-test
