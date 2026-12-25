# Comparison with Python misaki

`reference.tsv` holds the output of Python misaki without a neural fallback, for US English. The corpus is `cases.tsv` (percentages, prices, ranges, capitals and so on) and the `hard` and `prose` fixtures of the Swift tests. Python is a reference, not the truth: it reads `$-5` as “minus five” and drops the amount in `-$5`.

Compare the current code, and optionally list what changed since an earlier run:

```sh
bash Benchmarks/Python/run.sh before
bash Benchmarks/Python/run.sh after before
```

Each run keeps its corpus in `.build/python/RUN/input.txt`. The comparison stops if a run used other texts than the current `reference.tsv`. To compare with an older revision after changing the corpus, run that revision again.

The table has one row per part of the corpus, for each tagger (`apple` is the system tagger, `offline` the bundled one):

- **words**: words in the Python output, separated by spaces.
- **differ**: words that must be replaced, added or removed to turn one output into the other. Stress marks, punctuation and spaces count, so `ɹˌi əlˈɛkʃən` and `ɹˌiəlˈɛkʃən` differ by two words although they sound alike.
- **unknown**: `❓` markers in the MisakiKit output. Python has unknown words too, and they are not subtracted.
- **lost**: MisakiKit tokens with a letter, a digit or one of `%&+@` but without any sound. A sound missing from a part of a token, a lost minus or a lost currency is not counted here, only in **differ**.

Below the table, “closer” and “further” compare **differ** of the two runs for one text. They measure agreement with Python, not correctness: a deliberate fix can be further from it. Results of the system tagger also depend on the version of macOS.

`swift test` and the package itself do not use Python. Rebuild the reference only after changing the corpus or the pinned versions, with Python 3.12:

```sh
python3.12 -m venv .build/python/venv
.build/python/venv/bin/pip install -r Benchmarks/Python/requirements.txt
.build/python/venv/bin/python Benchmarks/Python/reference.py
```
