"""Recompute every comparison from the two raw votes. No API access."""
import csv
import json
import math
from collections import Counter
from statistics import mean, median

from api import ANSWER, JUDGES, read
from controls import CONTROLS
from prepare import COMBOS, NUDGE, OUTPUT
from run import comparisons, result, select, verdict

ARMS = "ABCDEF"


def sign_p(w, l):
    n = w + l
    return min(1.0, 2 * sum(math.comb(n, k) for k in range(min(w, l) + 1)) / 2**n)


def holm(values):
    out = {}
    bound = 0.0
    for i, key in enumerate(sorted(values, key=values.get)):
        bound = max(bound, min(1, (len(values)-i) * values[key]))
        out[key] = bound
    return out


def describe(labels):
    c = Counter(labels)
    n = len(labels)
    stable = c["W"] + c["T"] + c["L"]
    return [f'{c["W"]}/{c["T"]}/{c["L"]}', f"{stable}/{n} ({stable/n:.1%})",
            f'{c["U"]}/{n} ({c["U"]/n:.1%})', c["?"]]


def table(columns, rows):
    def line(items):
        return "| " + " | ".join(map(str, items)) + " |"
    return "\n".join([line(columns), line(["---"] * len(columns)), *map(line, rows)])


def write(folder):
    cases = json.loads((folder / "cases.json").read_text())
    answers = read(folder / "answers.jsonl")
    votes = read(folder / "votes.jsonl")
    dev = [c for c in cases if c["split"] == "dev"]
    test = [c for c in cases if c["split"] == "test"]
    selected = select(dev, answers, votes)
    groups = {cat: [c for c in test if c["category"] == cat]
              for cat in sorted({c["category"] for c in test})}
    pairs = comparisons(ARMS)
    out = ["# PurrType answer evaluation", f"**{len(test)} test dictations** · {len(dev)} development dictations · "
           f"answerer `{ANSWER}` · temperature 0 for every call.",
           f"A is raw. B is production Smart. C replaces B’s headings with XML tags. "
           f"D appends “{NUDGE}” to B. E appends “{OUTPUT}” to B. F combines **{selected}** on B.",
           "W/T/L is the challenger’s consistent wins, ties and losses against the named baseline. "
           "Both orders must agree on the same response or both tie. U denotes conflicting orders. "
           "Invalid pairs have a missing usable verdict and count in neither column. Rates use all attempted pairs. "
           "A tie can mean both answers were incorrect."]

    def labels(rows, base, arm, model):
        return [result(votes, c["id"], base, arm, model) for c in rows]

    def metrics(rows, base, arm, model):
        return describe(labels(rows, base, arm, model))

    cols = ["W/T/L", "Consistent", "Unstable", "Invalid"]
    adjusted = {}
    by_model = {}
    for model in JUDGES:
        p = {}
        for base, arm in pairs:
            count = Counter(labels(test, base, arm, model))
            p[base, arm] = sign_p(count["W"], count["L"])
            by_model[model, base, arm] = count
        adjusted[model] = holm(p)
        out += [f"## {model}", table(["Arm", "Against", *cols, "Exact p", "Holm p"],
                [[arm, base, *metrics(test, base, arm, model), f"{p[base, arm]:.4f}",
                  f"{adjusted[model][base, arm]:.4f}"] for base, arm in pairs])]
    out += ["Two-sided exact sign tests use only stable wins and losses. Holm adjustment covers the nine "
            "overall comparisons within each judge. Categories are descriptive. No power or equivalence claim.",
            "## Verdicts against raw", "The decision rule requires both judges to show a significant result "
            "in the same direction at adjusted p < 0.05. A disagreement or a result from only one judge "
            "does not justify switching defaults."]
    for arm in ARMS[1:]:
        decisions = []
        for model in JUDGES:
            c = by_model[model, "A", arm]
            decisions.append(0 if adjusted[model]["A", arm] >= .05 else
                             (1 if c["W"] > c["L"] else -1))
        finding = {(1, 1): "measurable improvement", (-1, -1): "measurable loss",
                   (0, 0): "no measurable difference"}.get(tuple(decisions), "mixed evidence across judges")
        out.append(f"**{arm}** — {finding}.")
    out += ["## Agreement between judges",
            "A disagreement includes a tie versus a directional preference. Reversals are the subset "
            "where the two models picked opposite winners. Each pair is counted once."]
    disagreements = []
    with (folder / "pairs.csv").open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["case", "category", "base", "arm", *JUDGES, "identical_prompt", "identical_answer"])
        for base, arm in pairs:
            both = diff = opposite = 0
            for c in test:
                a, b = [result(votes, c["id"], base, arm, m) for m in JUDGES]
                if a in "WTL" and b in "WTL":
                    both += 1
                    diff += a != b
                    opposite += {a, b} == {"W", "L"}
                writer.writerow([c["id"], c["category"], base, arm, a, b,
                                 c["prompts"][base] == c["prompts"][selected if arm == "F" else arm],
                                 answers[c["id"]+"/"+base]["text"] == answers[c["id"]+"/"+arm]["text"]])
            disagreements.append([arm, base, both, diff, opposite, len(test)-both])
    out.append(table(["Arm", "Against", "Both stable", "Disagree", "Reversals", "Other pairs"], disagreements))

    out += ["## Tokens and latency",
            "Tokens are provider counts per answer, including chat overhead. End-to-end time in seconds "
            "adds local formatting to wall time from starting the API call through response decoding, "
            "including retries. Queueing, compilation, transcription and judging are excluded. "
            "P95 is nearest rank. Length counts answers that hit the 768-token cap. "
            "The main tables retain these answers and exclude repeated probes."]
    def costs(rows, arm):
        calls = [answers[c["id"]+"/"+arm] for c in rows]
        ms = [r["ms"]+c["format_ms"][selected if arm == "F" else arm] for c, r in zip(rows, calls)]
        return [arm, len(rows), *(f"{mean(r[k] for r in calls):.1f}" for k in ("input", "output")),
                f"{mean(ms)/1000:.3f}", f"{median(ms)/1000:.3f}",
                f"{sorted(ms)[math.ceil(.95*len(ms))-1]/1000:.3f}",
                sum(r["finish"] == "length" for r in calls), sum(r["attempts"] > 1 for r in calls)]
    cost_cols = ["Arm","N","Mean in","Mean out","Mean s","Median s","P95 s","Length","Retried"]
    out.append(table(cost_cols, [costs(test, arm) for arm in ARMS]))
    out += ["## Temperature-zero probes",
            "Independent identical requests, with no change in answer order. Judge reproducibility "
            "compares parsed votes. These probes are excluded from pair scores."]
    repeats = []
    for model, records in [(ANSWER, answers), *[(m, votes) for m in JUDGES]]:
        repeated = [(r, records[k.removesuffix("/repeat")]) for k, r in records.items()
                    if k.endswith("/repeat") and r["model"] == model]
        exact = sum(a["text"] == b["text"] for a, b in repeated)
        same = sum(verdict(a) == verdict(b) != "?" for a, b in repeated) if model in JUDGES else "—"
        repeats.append([model, len(repeated), exact, same])
    out.append(table(["Model", "Repeats", "Identical text", "Same valid verdict"], repeats))
    controls = read(folder / "controls.jsonl")
    control_rows = []
    for key, good, bad in CONTROLS:
        expected = "T" if good == bad else "L"
        observed = [result(controls, key, "control", "reference", m) for m in JUDGES]
        control_rows.append([key, expected, *observed])
    out += ["## Known-answer controls",
            "The stronger response was placed in the baseline slot before swapping. L here means "
            "the weaker challenger lost in both orders. Two controls pair identical answers. "
            "Judges returned separate short factual assessments and one JSON winner. Only completed, "
            "parseable votes count. Controls never enter selection or test scores.",
            table(["Case", "Expected", *JUDGES], control_rows)]
    out += ["## Sensitivity to the answer limit",
            "Descriptive comparison excluding pairs where either response hit the token limit. "
            "Different arms can lose different cases, so the complete tables remain primary.",
            table(["Judge","Arm","Against",*cols], [
                [model, arm, base, *metrics(rows, base, arm, model)]
                for model in JUDGES for base, arm in pairs
                for rows in [[c for c in test if all(answers[c["id"]+"/"+k]["finish"] == "stop"
                                                        for k in (base, arm))]] if rows])]
    out += ["## Formatter audit", "The Swift validator can reject a candidate and return raw. "
            "The independent audit checks the delivered text, including list and prose expectations. "
            "Deliberately leaving a count mismatch as prose is a formatting decision, not a validation rejection."]
    def audit_row(name, rows):
        counts = Counter(c["swift"]["outcome"] for c in rows)
        rejects = counts["rejectedByValidation"]
        return [name, len(rows), sum(c["raw"] != c["swift"]["text"] for c in rows),
                sum(bool(c["swift"]["added"]) for c in rows), sum(bool(c["errors"]) for c in rows),
                f"{rejects}/{len(rows)} ({rejects/len(rows):.1%})", counts["rawFallback"],
                f'{mean(c["swift"]["ms"] for c in rows):.2f}']
    out.append(table(["Group","N","Changed","Headings","Mismatches","Rejected","Other fallback","Mean ms"],
                     [audit_row(k,v) for k,v in [("Dev",dev),("Test",test),*groups.items()]]))
    out += ["## When the prompt actually changed",
            "Secondary view excluding byte-identical prompts. For C against B this isolates dictations "
            "that actually received XML tags. The primary tables always include all test cases."]
    for model in JUDGES:
        subset = []
        for base, arm in pairs:
            rows = [c for c in test if c["prompts"][base] != c["prompts"][selected if arm == "F" else arm]]
            if rows:
                subset.append([arm, base, *metrics(rows, base, arm, model)])
        out.extend([f"### {model}", table(["Arm","Against",*cols], subset)])
    out += ["## Selection on development cases",
            "All four two- or three-booster combinations competed against raw. F maximizes the sum of "
            "stable wins minus losses across both judges. Unstable comparisons contribute zero. Ties "
            "favor fewer total input tokens, then the order shown. Development data is excluded above.",
            table(["Combination", "Judge", *cols, "Input total"],
                  [[arm, m, *metrics(dev,"A",arm,m),sum(answers[c["id"]+"/"+arm]["input"] for c in dev)]
                   for arm in COMBOS for m in JUDGES])]
    out += ["## Test outcomes by category"]
    for model in JUDGES:
        for base in "AB":
            out += [f"### {model} against {base}",
                    table(["Category","Arm",*cols],
                          [[category, arm, *metrics(rows,base,arm,model)] for category, rows in groups.items()
                           for b, arm in pairs if base == b])]
    out += ["## Test costs by category", table(["Category",*cost_cols],
             [[category,*costs(rows,arm)] for category,rows in groups.items() for arm in ARMS])]
    out += ["## Request accounting", "Includes development, test, control and repeat calls for the final protocol. Excludes pilot-only calls. A retried call "
            "contributes the final successful response’s usage only.",
            table(["Model","Calls","Prompt tokens","Answer tokens"], [[model, len(rows),
                  sum(r["input"] for r in rows),sum(r["output"] for r in rows)]
                  for model in (ANSWER,*JUDGES) for rows in
                  [[r for r in [*answers.values(),*votes.values(),*controls.values()] if r["model"] == model]]])]
    (folder / "metrics.md").write_text("\n\n".join(out)+"\n")
    print("Wrote", folder / "metrics.md")
