"""Pack NLTK averaged_perceptron_tagger_eng.weights.json, preserving thousandths."""
import hashlib
import json
import struct
import sys
from decimal import Decimal
from pathlib import Path

raw = Path(sys.argv[1]).read_bytes()
if hashlib.sha256(raw).hexdigest() != '789e8e35f6fac656d9b7eccea29ba4e8a137cbb5b525dd31f39e4291a9e80832':
    raise ValueError("Unexpected NLTK weights version")
rows = json.loads(raw, parse_float=Decimal)
tags = sorted({tag for row in rows.values() for tag in row})
ids = {tag: i for i, tag in enumerate(tags)}
# 32-bit little-endian offsets. Linear probing, zero means an empty slot.
slots = 1 << 17
data = bytearray(b'POS1' + struct.pack('<I', slots))
data.extend(bytes(slots * 4))
data.extend((' '.join(tags) + '\0').encode())
for name, row in sorted(rows.items()):
    key = name.encode()
    h = 2166136261
    for byte in key:
        h = (h ^ byte) * 16777619 & 0xffffffff
    index = h % slots
    while struct.unpack_from('<I', data, 8 + index * 4)[0]:
        index = (index + 1) % slots
    struct.pack_into('<I', data, 8 + index * 4, len(data))
    data.extend(bytes([len(key), len(row)]) + key)
    for tag, weight in sorted(row.items()):
        scaled = int(weight * 1000)
        if scaled != weight * 1000:
            raise ValueError(weight)
        data.extend(struct.pack('<Bh', ids[tag], scaled - 8192))
Path(sys.argv[2]).write_bytes(data)
