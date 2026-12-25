"""Compare MisakiKit runs with reference.tsv and with each other. Needs only the standard library.

compare.py input RUN        write the corpus to the folder of RUN, for the runner
compare.py RUN [OLD_RUN]    print metrics of RUN, and what changed since OLD_RUN
"""
import json
import sys
from difflib import SequenceMatcher
from pathlib import Path

here = Path(__file__).parent
root = here.parent.parent / ".build/python"
rows = [line.split("\t") for line in (here / "reference.tsv").read_text(encoding="utf-8").splitlines()]

texts = "".join(text + "\n" for _, text, _ in rows)

def distance(left, right):
    """Words that differ between two phoneme strings."""
    left, right = left.split(), right.split()
    return sum(max(b - a, d - c) for op, a, b, c, d in SequenceMatcher(None, left, right, autojunk=False).get_opcodes()
               if op != "equal")

def load(run, mode):
    """Output of a run. Rows are matched by position, so the run must have used exactly the texts of reference.tsv."""
    folder = root / run
    corpus = folder / "input.txt"
    if not corpus.exists():
        sys.exit(f"{run}: no input.txt, so its corpus is unknown. Run it again with run.sh.")
    if corpus.read_text(encoding="utf-8") != texts:
        sys.exit(f"{run}: made with another corpus than the current reference.tsv. Run it again with run.sh.")
    output = json.loads((folder / f"{mode}.json").read_text(encoding="utf-8"))
    if len(output) != len(rows):
        sys.exit(f"{run} {mode}: {len(output)} rows instead of {len(rows)}. Run it again with run.sh.")
    return output

def is_lost(text, phonemes):
    """A token that should be spoken but has no sound. A currency sign is spoken after its amount."""
    return not phonemes.strip() and any(c.isalnum() or c in "%&+@" for c in text)

def report(run, mode):
    output = load(run, mode)
    print(f"\n{run} {mode}\n{'corpus':8}{'words':>7}{'differ':>8}{'unknown':>9}{'lost':>6}")
    for name in ("cases", "hard", "prose"):
        part = [(ref, o) for (category, _, ref), o in zip(rows, output) if category.startswith(name)]
        print(f"{name:8}{sum(len(ref.split()) for ref, _ in part):7}"
              f"{sum(distance(ref, o[0]) for ref, o in part):8}"
              f"{sum(o[0].count('❓') for _, o in part):9}"
              f"{sum(is_lost(t, p) for _, o in part for t, p in zip(o[1], o[2])):6}")

def changes(run, old, mode):
    print(f"\n{mode}: changes since {old}")
    for (category, text, ref), new, before in zip(rows, load(run, mode), load(old, mode)):
        if new[0] == before[0]: continue
        delta = distance(ref, new[0]) - distance(ref, before[0])
        verdict = "closer to Python" if delta < 0 else "further from Python" if delta > 0 else "equally far from Python"
        print(f"[{category}] {text}\n  old    {before[0]}\n  new    {new[0]}\n  Python {ref}\n  {verdict}")

if len(sys.argv) == 3 and sys.argv[1] == "input":
    folder = root / sys.argv[2]
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "input.txt").write_text(texts, encoding="utf-8")
elif len(sys.argv) in (2, 3):
    for mode in ("apple", "offline"):
        report(sys.argv[1], mode)
        if len(sys.argv) == 3:
            changes(sys.argv[1], sys.argv[2], mode)
else:
    sys.exit(__doc__)
