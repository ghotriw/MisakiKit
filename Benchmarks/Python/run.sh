#!/bin/bash
# Usage: run.sh RUN [OLD_RUN]. Runs both taggers on the corpus and prints the comparison. Needs no Python packages.
set -euo pipefail
cd "$(dirname "$0")/../.."
out=".build/python/$1"
swift build -c release --product POSBenchmark
rm -f "$out/apple.json" "$out/offline.json"  # never pair old output with a new corpus
python3 Benchmarks/Python/compare.py input "$1"
for mode in apple offline; do
  .build/release/POSBenchmark "$mode" "$out/input.txt" "$out" > /dev/null
done
python3 Benchmarks/Python/compare.py "$@"
