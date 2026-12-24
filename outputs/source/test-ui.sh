#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p ../../work
swiftc -parse-as-library -D HUNTER_TESTS -module-cache-path ../../work/modules \
  App.swift ModelTests.swift -o ../../work/model-tests
../../work/model-tests
