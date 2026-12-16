from time import perf_counter
from pathlib import Path
import json, resource
from misaki.en import G2P
root = Path(".build/pos")
rows = (root/"input.txt").read_text().splitlines()
start = perf_counter()
model = G2P(trf=False, fallback=None, british=False)
ready = perf_counter()
results = [model(s) for s in rows]
end = perf_counter()
print(ready-start, end-ready, resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
(root/"python.json").write_text(json.dumps([[ph,[t.text for t in ts]] for ph,ts in results]))
