#!/usr/bin/env bash
# Runs the Planner tests (pure logic, no UI). Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -target "$(uname -m)-apple-macosx13.0" \
  Sources/VoltKnock/Planner.swift Sources/VoltKnock/Config.swift Tests/PlannerTests/main.swift \
  -o build/planner-tests
build/planner-tests
