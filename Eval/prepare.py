"""Run production Swift on synthetic data and independently audit content."""
import csv
import json
import re
import subprocess
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
HEAD = re.compile(r"^## ([A-Za-z ]+)$", re.M)
MARKER = re.compile(r"^(?:\d+\. |- (?:\[ \] )?)", re.M)
NUDGE = "Think step by step before answering."
OUTPUT = "Output format: Follow any requested format exactly. Otherwise use clear sections for multipart answers."
COMBOS = ("CD", "CE", "DE", "CDE")


def tokens(text):
    return re.findall(r"[\w]+(?:['’]\w+)*|[=<>+%$@/\\]+", text.lower())


def reachable(raw, payload, cues, substitutions):
    """No global filler/ordinal exemptions. Traverse only recorded cue edges."""
    a, b = tokens(raw), tokens(payload)
    drops = [tokens(c) for c in cues if tokens(c)]
    todo, seen = [(0, 0)], set()
    while todo:
        i, j = todo.pop()
        if (i, j) in seen:
            continue
        seen.add((i, j))
        if i == len(a) and j == len(b):
            return True
        if i == len(a):
            continue
        if j < len(b) and (a[i] == b[j] or
                           (substitutions.get(a[i]) == b[j] and b[j].replace("'", "") == a[i])):
            todo.append((i + 1, j + 1))
        for cue in drops:
            if a[i:i+len(cue)] == cue:
                todo.append((i + len(cue), j))
    return False


def audit(c, sample):
    raw, text = c["raw"], sample["text"]
    heads = HEAD.findall(text)
    layout = c["layout"]
    errors = []
    if layout == "prose":
        if heads or MARKER.search(text) or "\n" in text:
            errors.append("unexpected structure")
    elif layout == "list":
        if len(MARKER.findall(text)) < 2:
            errors.append("missing list")
    elif not set(layout.split("+")).issubset(heads):
        errors.append("missing sections")
    # Explicit list and hesitation cues come from the hand-authored manifest.
    # Semantic headings are matched in order against actual Swift provenance.
    if heads != sample["added"]:
        errors.append("unrecorded heading")
    cues = c["allowed_cues"].split("|")
    # Only a structural 'and' is implicit in a coordinate split. An arbitrary
    # phrase cannot justify its own removal just by entering the Swift plan.
    for phrase in sample["dropped"]:
        if phrase.lower().strip() not in cues + ["and"]:
            errors.append("unexpected Swift drop")
        else:
            cues.append(phrase)
    payload = MARKER.sub("", HEAD.sub("", text))
    if not reachable(raw, payload, cues, sample["substitutions"]):
        errors.append("content mismatch")
    for literal in re.findall(r"`[^`]+`|https?://\S+|\b\w+_\w+|\b\w+\(\)", raw):
        if literal.rstrip(".,") not in text:
            errors.append("changed literal")
    return errors


def variant(smart, arm):
    # Only generated section headers change. Preamble, lists, and literal
    # payloads remain byte-for-byte identical between the two representations.
    if "C" in arm:
        parts = HEAD.split(smart)
        blocks = [parts[0]]
        for name, body in zip(parts[1::2], parts[2::2]):
            tag = name.lower().replace(" ", "-")
            content, sep, rest = body.removeprefix("\n\n").partition("\n\n")
            blocks.append(f"<{tag}>\n{content}\n</{tag}>{sep}{rest}")
        smart = "".join(blocks)
    return "\n\n".join([smart] + ([NUDGE] if "D" in arm else []) + ([OUTPUT] if "E" in arm else []))


def restored(text, arm, headings):
    """Prove that stripping only the declared treatments recovers B exactly."""
    for flag, line in (("E", OUTPUT), ("D", NUDGE)):
        if flag in arm:
            suffix = "\n\n" + line
            if not text.endswith(suffix):
                return None
            text = text[:-len(suffix)]
    if "C" in arm:
        for name in headings:
            tag = name.lower().replace(" ", "-")
            opening, closing = f"<{tag}>\n", f"\n</{tag}>"
            if opening not in text or closing not in text:
                return None
            text = text.replace(opening, "## " + name + "\n\n", 1).replace(closing, "", 1)
    return text


def prepare():
    with (HERE / "cases.tsv").open() as f:
        cases = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    for key in ("id", "raw"):
        if len({c[key] for c in cases}) != len(cases):
            raise ValueError(f"duplicate {key}")
    src = HERE.parent / "Sources/PurrTypeVoice"
    with tempfile.TemporaryDirectory() as tmp:
        exe = str(Path(tmp) / "format")
        subprocess.run(["swiftc", "-D", "PURRTYPE_FORMATTER_EVAL", "-swift-version", "5", *[str(src / (f + ".swift")) for f in
                        ("Clean", "FinalText", "PromptStructure", "SmartV2", "SmartV3", "SmartV4", "Vocabulary")],
                        str(HERE / "main.swift"), "-o", exe], check=True)
        data = "\n".join(c["raw"] for c in cases) + "\n"
        samples = subprocess.check_output([exe], input=data, text=True).splitlines()
    for c, line in zip(cases, samples, strict=True):
        sample = json.loads(line)
        c["swift"] = sample
        c["errors"] = audit(c, sample)
        c["prompts"] = {"A": c["raw"]}
        c["format_ms"] = {"A": 0}
        for arm in ("B", "C", "D", "E", *COMBOS):
            start = time.perf_counter()
            c["prompts"][arm] = variant(sample["text"], arm)
            c["format_ms"][arm] = sample["ms"] + 1000 * (time.perf_counter() - start)
            if restored(c["prompts"][arm], arm, sample["added"]) != sample["text"]:
                c["errors"].append(f"unrecorded change in {arm}")
    return cases


if __name__ == "__main__":
    rows = prepare()
    for c in rows:
        if c["errors"]:
            print(c["id"], c["errors"], c["swift"])
    print(len(rows), "cases checked")
    raise SystemExit(int(any(c["errors"] for c in rows)))
