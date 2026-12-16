# English tagging benchmark

Run from the repository root. Use a fresh run name for each build. The benchmark uses US pronunciation without BART. The macOS runner builds the POSBenchmark executable with SwiftPM in release mode. The iOS app links the same local MisakiKit package in Xcode Release. Use Python 3.11 with misaki[en] 0.9.4, spaCy 3.8.14 and en_core_web_sm 3.8.0.

```sh
mkdir -p .build/pos
curl -fsSL https://www.gutenberg.org/cache/epub/1342/pg1342.txt -o .build/pos/pride.txt
python3 Benchmarks/POS/corpus.py
python3 Benchmarks/POS/reference.py
bash Benchmarks/POS/mac.sh run1
# Optional. Requires XcodeGen, signing credentials, and an unlocked device.
TEAM=yourTeam DEVICE=yourUDID BUNDLE_ID=org.example.POSBench bash Benchmarks/POS/iphone.sh run1
python3 Benchmarks/POS/compare.py run1
```

The corpus combines six probes, the existing prose fixture and heuristic sentence splits from Jane Austen's *Pride and Prejudice* (Project Gutenberg #1342). The source checksum pins the edition. The 3,000 unique rows have SHA-256 `022d15e9a154a3ff31958b08765d23892ded0b9d2775e9c8ee8cb5299524990e`. Abbreviations and dialogue can affect sentence boundaries. This corpus favors literary prose and frequent honorifics.

The iOS script installs the app and runs it six times. `BUNDLE_ID` defaults to `com.ghotriw.MisakiPOSBench`. Set it to a unique identifier for your team to avoid replacing another installation.

Each Swift process reports initialization, first row and all rows including the first (ms), plus peak process RSS (MiB) before JSON serialization. Outputs are retained in memory. Python reports initialization and corpus seconds and peak RSS in bytes on macOS, excluding imports from timing. Its retained token objects differ from Swift. Compare memory within each implementation.

## Results

[Raw Swift measurements](measurements.csv) include three launches per mode. Before used the original local JSON perceptron. Intermediate used packed weights and checked the compound regex before scanning words. The final build checked for compounds only at a period or degree sign and corrected two additional `VBP` entries. These measurements predate the SwiftPM runner migration.

The current implementation applies all three present-tense (`VBP`) corrections in [PronunciationOverrides.swift](../../Sources/MisakiKit/English/Lexicon/PronunciationOverrides.swift) when loading the dictionary. It uses each dialect’s `DEFAULT` pronunciation for `read`, `reread` and `wound`, leaving the upstream JSON files unchanged.

To compare revisions, run the benchmark at each revision with a distinct run name and compare both apple.json and offline.json under .build/pos/<run>.

| Device and mode | Init ms | First ms | 3,000 rows ms | Peak MiB |
|---|---:|---:|---:|---:|
| Mac Apple final | 259 | 9.14 | 942 | 112.45 |
| Mac offline before | 601 | 1.73 | 1021 | 136.59 |
| Mac offline final | 264 | 1.96 | 971 | 96.44 |
| iPhone 14 Pro Apple final | 347 | 9.91 | 1606 | 182.50 |
| iPhone offline before | 608 | 1.69 | 835 | 210.58 |
| iPhone offline final | 341 | 5.96 | 940 | 171.41 |

Medians of three independent launches. Python Misaki on Mac took 425 ms to initialize and 6,202 ms for the corpus, with 441.6 MiB peak RSS. The first row is sensitive to cache state. Apple control timings varied across builds. The final offline output matched Mac on all three iPhone launches. Apple matched 3,000/3,000 phoneme strings twice and 1,220/3,000 once, with identical token text in all runs.

| Mac comparison | Identical token sequences | Identical phoneme strings |
|---|---:|---:|
| Apple vs Python | 2594 | 2020 |
| Offline before vs Python | 2094 | 1732 |
| Offline final vs Python | 2482 | 2088 |
| Offline before vs Apple | 2340 | 2483 |
| Offline final vs Apple | 2785 | 2831 |

These are whole-row agreement counts. Neither reference provides ground truth. The focused Swift tests check pronunciation independently. After the tokenizer and POS changes, the JSON model and packed model produced identical output on all rows. Integer accumulation can break floating-point near-ties differently on other inputs.

## Rebuilding the weights

Use the English averaged perceptron from NLTK data (averaged_perceptron_tagger_eng). The packer validates the source SHA-256 and exact thousandths. The dictionary and license remain in Resources/POS.

```sh
python3 Tools/POS/pack_weights.py averaged_perceptron_tagger_eng.weights.json Sources/MisakiKit/Resources/POS/weights.bin
```

Features use an open-addressed FNV-1a index with full UTF-8 key comparison. Each score entry stores a UInt8 tag ID and an Int16 value equal to weight × 1000 − 8192. The model range is −18.876 through 34.390. Restore the offset before summing in integer thousandths. Foundation maps the file when safe.
