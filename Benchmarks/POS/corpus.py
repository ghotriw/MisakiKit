from pathlib import Path
import hashlib, re
root = Path(".build/pos")
raw = (root/"pride.txt").read_bytes()
assert hashlib.sha256(raw).hexdigest() == "3f6bb9d6f78e0293b56acd4714dd68cb7d6d1d293402031ce9d5a216bcaf9d75"
book = raw.decode().replace("\r","")
book = book[book.index("It is a truth universally acknowledged"):]
rows = ["I have read it.", "I will read it.", "I read books every day.", "At 10 a.m. in the U.S.", "It is 20°C.", "Mr. Jones left at 5 p.m."]
rows += [s.split("\t")[2] for s in Path("Tests/MisakiKitTests/Fixtures/prose.tsv").read_text().splitlines()]
for p in book.split("\n\n"):
    for s in re.split(r"(?<!Mr\.)(?<!Mrs\.)(?<!Dr\.)(?<=[.!?]) +(?=[A-Z“])", " ".join(p.split())):
        if 30 <= len(s) <= 250 and "[" not in s:
            rows.append(s)
rows = list(dict.fromkeys(rows))[:3000]
assert len(rows)==3000
(root/"input.txt").write_text("\n".join(rows)+"\n")
