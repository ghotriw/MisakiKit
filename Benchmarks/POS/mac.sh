set -eu
d=.build/pos
mkdir -p "$d/$1"
swift build -c release --product POSBenchmark
bin=$(swift build -c release --show-bin-path)
for i in 1 2 3; do
  for mode in apple offline; do
    "$bin/POSBenchmark" "$mode" "$d/input.txt" "$d/$1"
  done
done
