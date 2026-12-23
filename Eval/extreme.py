"""Twenty long dictations. Offline replay by default, paid calls only with --live."""
import argparse
import csv
import json
import subprocess
import tempfile
from pathlib import Path

from api import answer, batch, encode
from prepare import HERE, HEAD, MARKER, reachable
from run import score

ARMS = {"A": "Raw", "B": "Smart", "C": "Smart v2"}


V3_ARMS = {"A": "Raw", "B": "Smart v2", "C": "Smart v3"}
V4_ARMS = {**V3_ARMS, "D": "Smart v4"}
LABELS = {"Context", "Input", "Task", "Constraints", "Correction", "Aside",
          "Actual behavior", "Expected behavior", "Output format"}


def restore_v3(row):
    if not row["added"]:
        return row["text"]
    blocks = row["text"].split("\n\n")
    labels = row["added"]
    if len(blocks) != len(labels):
        return None
    spans = []
    for i, (title, block) in enumerate(zip(labels, blocks)):
        if (title == "Answer only" and i == len(labels)-1 and i > 0
                and labels[i-1] == "Output format" and block == "Answer only:"):
            continue
        if title not in LABELS or not block.startswith(title + ": "):
            return None
        spans.append(block[len(title)+2:].replace("\n", " "))
    return " ".join(spans)


def restore_v4(row):
    blocks = row["text"].split("\n\n")
    if not row["added"]:
        return " ".join(blocks)
    tags = {"context", "request", "correction", "input", "actual_behavior",
            "expected_behavior", "output_format"}
    if len(blocks) < 2 or len(row["added"]) != 2 * len(blocks):
        return None
    bodies = []
    for i, block in enumerate(blocks):
        lines = block.split("\n")
        if len(lines) != 3 or lines[::2] != row["added"][2*i:2*i+2]:
            return None
        if not any(lines[::2] == [f"<{t}>", f"</{t}>"] for t in tags):
            return None
        bodies.append(lines[1])
    return " ".join(bodies)


def lossless(raw, row):
    if row["dropped"] or row["substitutions"]:
        return False
    if row.get("mode") == "smart-v4":
        return restore_v4(row) == raw
    if row.get("mode") == "smart-v3":
        return restore_v3(row) == raw
    if not row["added"]:
        return row["text"] == raw
    parts = row["text"].split("\n\n")
    return (len(parts) == 2*len(row["added"]) and
            parts[::2] == ["## " + title for title in row["added"]] and
            " ".join(parts[1::2]).encode() == raw.encode())


def prepare_extreme(v3=False, v4=False):
    dataset = "extreme-v4.tsv" if v4 else "extreme-v3.tsv" if v3 else "extreme.tsv"
    with (HERE / dataset).open() as f:
        cases = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    if len(cases) != 20 or len({c["id"] for c in cases}) != 20 or len({c["raw"] for c in cases}) != 20:
        raise ValueError("Expected 20 distinct cases")
    for c in cases:
        c["check"] = "The complete requested response is " + json.dumps(c["expected"]) + ". Respect the final correction and all explicit constraints."
        c["prompts"] = {"A": c["raw"]}
        c["formats"] = {}
    src = HERE.parent / "Sources/PurrTypeVoice"
    with tempfile.TemporaryDirectory() as tmp:
        exe = str(Path(tmp) / "format")
        subprocess.run(["swiftc", "-D", "PURRTYPE_FORMATTER_EVAL", "-swift-version", "5", *[str(src / (f + ".swift")) for f in
                        ("Clean", "FinalText", "PromptStructure", "SmartV2", "SmartV3", "SmartV4", "Vocabulary")],
                        str(HERE / "main.swift"), "-o", exe], check=True)
        data = "\n".join(c["raw"] for c in cases) + "\n"
        modes = ("smart-v2","smart-v3") if v3 else ("smart","smart-v2")
        if v4:
            modes = ("smart-v2", "smart-v3", "smart-v4")
        for arm, mode in zip("BCD", modes):
            lines = subprocess.check_output([exe, mode], input=data, text=True).splitlines()
            for c, line in zip(cases, lines, strict=True):
                row = json.loads(line)
                row["mode"] = mode
                payload = restore_v3(row) if mode == "smart-v3" else MARKER.sub("", HEAD.sub("", row["text"]))
                if mode == "smart-v4":
                    payload = restore_v4(row)
                if payload is None:
                    raise ValueError(f"Invalid {mode} delimiters")
                cues = row["dropped"] + (["and"] if mode == "smart" and MARKER.search(row["text"]) else [])
                row["graph_pass"] = reachable(c["raw"], payload, cues, row["substitutions"])
                if not row["graph_pass"]:
                    print("Content mismatch", c["id"], arm, row["text"])
                    if mode != "smart":
                        raise ValueError(f"{mode} failed the content audit")
                if mode != "smart" and not lossless(c["raw"], row):
                    raise ValueError(f"{c['id']} {mode} did not round-trip")
                c["prompts"][arm] = row["text"]
                c["formats"][arm] = row
    return cases


def evaluate(folder, live, v3=False, v4=False):
    arms = V4_ARMS if v4 else V3_ARMS if v3 else ARMS
    path = folder / "extreme.json"
    if live:
        new = prepare_extreme(v3, v4)
        folder.mkdir(parents=True, exist_ok=True)
        if path.exists():
            saved = json.loads(path.read_text())
            for a,b in zip(saved, new, strict=True):
                if any(a[k] != b[k] for k in ("id","expected","raw","category","prompts","check")):
                    raise ValueError("Frozen experiment changed. Use a new directory.")
        else:
            path.write_text(encode(new))
    cases = json.loads(path.read_text())
    if any(set(c["prompts"]) != set(arms) or
           (c["formats"]["C"].get("mode") == "smart-v3") != (v3 or v4) for c in cases):
        raise ValueError("Run directory does not match the selected experiment")
    jobs = []
    for i, c in enumerate(cases):
        for arm in arms:
            key = c["id"] + "/" + arm
            payload = answer(c["prompts"][arm])
            jobs.append((key, payload))
            if i % 4 == 0:
                jobs.append((key + "/repeat", payload))
    answers = batch(folder / "answers.jsonl", jobs, spacing=1.15, offline=not live)
    votes = score(folder, cases, arms, answers, offline=not live)
    if (len(answers), len(votes)) != ((100, 488) if v4 else (75, 248)):
        raise ValueError("Unexpected call count")
    return cases, answers, votes


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--live", action="store_true", help="Send synthetic cases to Mistral and use API credits")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--v4", action="store_true", help="Compare raw and Smart v2, v3 and v4")
    modes.add_argument("--v3", action="store_true", help="Compare raw, Smart v2 and Smart v3 on the new suite")
    args = parser.parse_args()
    data = evaluate(args.folder, args.live, args.v3, args.v4)
    from extreme_report import write
    write(args.folder, *data, v3=args.v3, v4=args.v4)
