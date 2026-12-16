"""Compare phoneme strings and returned token text, both at whole-row granularity."""
import json
import sys
from pathlib import Path

root = Path(".build/pos")
rows = (root/"input.txt").read_text().splitlines()
reference = json.loads((root/"python.json").read_text())

def compare(label, left, right):
    assert len(left) == len(right) == len(rows)
    tokens = sum(a[1] == b[1] for a,b in zip(left,right))
    phones = sum(a[0] == b[0] for a,b in zip(left,right))
    print(f"{label}: tokens {tokens}, phonemes {phones} / {len(rows)}")

for name in sys.argv[1:]:
    folder = root/name
    mac = {}
    for mode in ["apple", "offline"]:
        mac[mode] = json.loads((folder/f"{mode}.json").read_text())
        compare(f"{name} {mode} vs Python", mac[mode], reference)
        for device in sorted((folder/"phone").glob(f"{mode}-*.json")):
            compare(f"{name} {device.stem} vs Mac", json.loads(device.read_text()), mac[mode])
    compare(f"{name} offline vs Apple", mac["offline"], mac["apple"])
