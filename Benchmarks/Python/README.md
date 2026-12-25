# Comparison with Python misaki

`reference.tsv` holds the output of Python misaki without a neural fallback, for US English. The corpus is `cases.tsv` (percentages, prices, ranges, capitals and so on) and the `hard` and `prose` fixtures of the Swift tests. Python is a reference, not the truth: it reads `$-5` as “minus five” and drops the amount in `-$5`.

Compare the current code, and optionally list what changed since an earlier run:

```sh
bash Benchmarks/Python/run.sh before
bash Benchmarks/Python/run.sh after before
```

- **differ**: words that differ from Python.
- **unknown**: `❓` markers.
- **lost**: tokens with a letter, a digit or one of `%&+@` that have no sound.

`swift test` and the package itself do not use Python. Rebuild the reference only after changing the corpus or the pinned versions, with Python 3.12:

```sh
python3.12 -m venv .build/python/venv
.build/python/venv/bin/pip install -r Benchmarks/Python/requirements.txt
.build/python/venv/bin/python Benchmarks/Python/reference.py
```
