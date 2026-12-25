#!/bin/bash
# Usage: run.sh RUN [OLD_RUN]. Runs both taggers on the corpus and prints the comparison. Needs no Python packages.
set -euo pipefail
cd "$(dirname "$0")/../.."
out=".build/python/$1"
python3 Benchmarks/Python/compare.py input
mkdir -p "$out"
swift build -c release --product POSBenchmark
for mode in apple offline; do
  .build/release/POSBenchmark "$mode" .build/python/input.txt "$out" > /dev/null
done
python3 Benchmarks/Python/compare.py "$@"
