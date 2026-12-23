"""Offline by default. A live evaluation sends only the bundled synthetic cases."""
import argparse
import json
from pathlib import Path

from api import JUDGES, answer, batch, encode, judge
from prepare import COMBOS, prepare
from controls import CONTROLS, controls


def generate(folder, rows, arms, selected=None, offline=False):
    jobs = []
    for i, c in enumerate(rows):
        for arm in arms:
            key = c["id"] + "/" + arm
            prompt = c["prompts"][selected if arm == "F" else arm]
            jobs.append((key, answer(prompt)))
            if selected and i % 5 == 0 and arm == "ABCDEF"[(i // 5) % 6]:
                jobs.append((key + "/repeat", answer(prompt)))
    return batch(folder / "answers.jsonl", jobs, spacing=1.15, offline=offline)


def freeze(folder):
    folder.mkdir(exist_ok=True, parents=True)
    path = folder / "cases.json"
    cases = prepare()
    for c in cases:
        if c["errors"]:
            print("REVIEW", c["id"], c["errors"])
    if path.exists():
        saved = json.loads(path.read_text())
        def stable(rows):
            return [{k: c[k] for k in ("id", "split", "category", "raw", "check", "prompts",
                                        "layout", "allowed_cues", "errors")} for c in rows]
        if stable(saved) != stable(cases):
            raise ValueError("cases changed, use a fresh directory")
        return saved
    path.write_text(encode(cases))
    return cases


def comparisons(arms):
    if tuple(arms) == tuple("ABCD"):
        return [(base, arm) for base in arms for arm in arms if base < arm]
    return [(base, arm) for base in ("A", "B") if base in arms
            for arm in arms if arm not in ("A", base)]


def score(folder, rows, arms, answers, offline=False):
    jobs = []
    for i, c in enumerate(rows):
        for base, arm in comparisons(arms):
            key = f"{c['id']}/{base}/{arm}"
            a, b = [answers[c["id"] + "/" + k]["text"] for k in (base, arm)]
            for model in JUDGES:
                for order, pair in enumerate(((a, b), (b, a))):
                    name = f"{key}/{model}/{order}"
                    payload = judge(model, c, *pair)
                    jobs.append((name, payload))
                    if base == "A" and arm == "B" and i % 5 == 0 and order == 0:
                        jobs.append((name + "/repeat", payload))
    return batch(folder / "votes.jsonl", jobs, workers=20, offline=offline)


def verdict(row):
    try:
        v = json.loads(row["text"])["winner"]
    except (ValueError, KeyError, TypeError):
        return "?"
    return v if row["finish"] == "stop" and v in ("A", "B", "T") else "?"


def result(votes, case_id, base, arm, model):
    key = f"{case_id}/{base}/{arm}/{model}/"
    left, right = [verdict(votes[key + str(i)]) for i in (0, 1)]
    if "?" in (left, right):
        return "?"
    if left != {"A": "B", "B": "A", "T": "T"}[right]:
        return "U"
    return {"A": "L", "T": "T", "B": "W"}[left]


def select(dev, answers, votes):
    # Each judge scores each case once. Unstable results have no direction.
    ranking = {}
    for arm in COMBOS:
        outcomes = [result(votes, c["id"], "A", arm, model)
                    for c in dev for model in JUDGES]
        if "?" in outcomes:
            raise ValueError("invalid development vote")
        ranking[arm] = (outcomes.count("W") - outcomes.count("L"),
                        -sum(answers[c["id"] + "/" + arm]["input"] for c in dev))
    return max(COMBOS, key=ranking.get)


def evaluate(folder, offline):
    cases = json.loads((folder / "cases.json").read_text()) if offline else freeze(folder)
    if any(c["errors"] for c in cases):
        raise SystemExit("Review formatter mismatches before running the live comparison")
    dev = [c for c in cases if c["split"] == "dev"]
    test = [c for c in cases if c["split"] == "test"]
    checks = controls(folder, cases, offline)
    for model in JUDGES:
        hits = sum(result(checks, key, "control", "reference", model) == ("T" if a == b else "L")
                   for key, a, b in CONTROLS)
        print(f"{model} controls {hits}/{len(CONTROLS)}")
        if hits < len(CONTROLS):
            print("WARNING: inspect controls before interpreting scores")
    arms = ("A", *COMBOS)
    answers = generate(folder, dev, arms, offline=offline)
    votes = score(folder, dev, arms, answers, offline)
    selected = select(dev, answers, votes)
    print("Selected F =", selected, flush=True)
    answers = generate(folder, test, "ABCDEF", selected, offline)
    votes = score(folder, test, "ABCDEF", answers, offline)
    repeats = len(test[::5])
    expected = (len(dev)*(1+len(COMBOS)) + len(test)*6 + repeats,
                (len(dev)*len(COMBOS)*2 + len(test)*18 + repeats)*len(JUDGES),
                len(CONTROLS)*2*len(JUDGES))
    if (len(answers),len(votes),len(checks)) != expected:
        raise ValueError("unexpected extra calls in run directory")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--live", action="store_true", help="Send synthetic data to Mistral. Uses API credits.")
    args = parser.parse_args()
    evaluate(args.folder, offline=not args.live)
    from report import write
    write(args.folder)
