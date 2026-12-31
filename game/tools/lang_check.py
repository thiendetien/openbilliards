# Copyright (c) 2026 Bida Sim fork authors.
#
# lang_check.py — what the game says in Vietnamese and scripts/lang_en.gd does not have in
# English, what it has and nobody says any more, and %-marks that do not match.
#   python game/tools/lang_check.py            (nothing printed but the count: all is well)
import glob
import os
import re
import sys

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.stdout.reconfigure(encoding="utf-8")
TEXT = re.compile(r'"((?:[^"\\]|\\.)*)"')
ACCENT = re.compile("[À-ỹ]")
MARK = re.compile(r"%[+.\d]*[a-z%]")
AS_IS = {"Tiếng Việt", "1×", "½×", "¼×"}      # the same in every language

said, every = [], set()
for path in sorted(glob.glob("scripts/*.gd")):
    if os.path.basename(path) in ("lang.gd", "lang_en.gd"):
        continue
    names = False                             # cup.gd: nicknames stay as they are
    for line in open(path, encoding="utf-8"):
        if line.strip().startswith("#"):
            continue
        names = names or "const PEOPLE" in line
        if names:
            names = not line.startswith("]")
            continue
        note = TEXT.sub(lambda m: "x" * len(m[0]), line).find("#")
        for m in TEXT.finditer(line):
            if note < 0 or m.start() < note:
                every.add(m[1])
                if ACCENT.search(m[1]) and m[1] not in said:
                    said.append(m[1])
for line in open("assets/legal/licenses.txt", encoding="utf-8"):
    if line.startswith("@@@ "):
        for part in line[4:].strip().split(" | "):
            every.add(part)
            if ACCENT.search(part):
                said.append(part)

words = {}
for line in open("scripts/lang_en.gd", encoding="utf-8"):
    m = re.match(r'\t"((?:[^"\\]|\\.)*)": "((?:[^"\\]|\\.)*)",$', line)
    if m:
        words[m[1]] = m[2]
wrong = 0
for title, found in [
    ("not translated", [s for s in said if s not in words and s not in AS_IS]),
    ("no longer said", [s for s in words if s not in every]),
    ("marks differ", [s for s in words if MARK.findall(s) != MARK.findall(words[s])]),
]:
    wrong += len(found)
    for s in found:
        print("%s: %s" % (title, s))
print("%d sentences" % len(words))
sys.exit(1 if wrong else 0)
