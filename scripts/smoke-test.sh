#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TASK_TEST_ROOT=$(mktemp -d /tmp/xuanxuan-smoke.XXXXXX)
trap 'rm -rf "$TASK_TEST_ROOT"' EXIT
run_smoke_test() {
  local name=$1
  shift
  local bundle="$TASK_TEST_ROOT/$name.app/Contents"
  mkdir -p "$bundle/MacOS" "$bundle/Resources"
  cp -R Examples/DemoWorkspace "$bundle/Resources/"
  xcrun swiftc -module-cache-path "$TASK_TEST_ROOT/cache" "$@" Tests/ProjectChecks.swift \
    "Tests/$name.swift" -o "$bundle/MacOS/$name"
  XUANXUAN_DEMO_ROOT="$TASK_TEST_ROOT/$name-data" "$bundle/MacOS/$name"
}

TASK_SWIFT_SOURCES=(mobile-sync/Sources/XuanxuanCore/WorkspaceFormat.swift)
for TASK_SOURCE in native-writing-app/Sources/*.swift; do
  [[ "$TASK_SOURCE" == */main.swift ]] || TASK_SWIFT_SOURCES+=("$TASK_SOURCE")
done
run_smoke_test MacSmoke "${TASK_SWIFT_SOURCES[@]}"
run_smoke_test CoreSmoke mobile-sync/Sources/XuanxuanCore/*.swift
