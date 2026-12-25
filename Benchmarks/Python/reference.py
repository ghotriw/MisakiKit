"""Write reference.tsv: what Python misaki says for the shared corpus. See README.md."""
import csv
import sys
import types
from pathlib import Path

# The neural fallback is off, so its heavy imports are not needed.
sys.modules["torch"] = types.ModuleType("torch")
sys.modules["transformers"] = types.ModuleType("transformers")
sys.modules["transformers"].BartForConditionalGeneration = None
from misaki.en import G2P

here = Path(__file__).parent
fixtures = here.parent.parent / "Tests/MisakiKitTests/Fixtures"

def corpus():
    for line in (here / "cases.tsv").read_text(encoding="utf-8").splitlines():
        category, text = line.split("\t")
        yield "cases/" + category, text
    for name in ("hard", "prose"):
        for line in (fixtures / f"{name}.tsv").read_text(encoding="utf-8").splitlines():
            _, category, text = line.split("\t")
            yield f"{name}/{category}", text

g2p = G2P(fallback=lambda token: (None, None))
g2p.fallback = None  # the constructor would replace None with the network
with open(here / "reference.tsv", "w", encoding="utf-8", newline="") as file:
    out = csv.writer(file, delimiter="\t", lineterminator="\n", quoting=csv.QUOTE_NONE, quotechar=None)
    for category, text in corpus():
        out.writerow([category, text, g2p(text)[0]])
