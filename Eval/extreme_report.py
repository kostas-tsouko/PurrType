"""Reproducible, paired scoring of the extreme dictation run."""
import csv
import math
from statistics import mean, median

from api import ANSWER, JUDGES
from extreme import ARMS, V3_ARMS, V4_ARMS, lossless
from report import describe, holm, sign_p, table
from run import comparisons, result, verdict


def write(folder, cases, answers, votes, v3=False, v4=False):
    arms = V4_ARMS if v4 else V3_ARMS if v3 else ARMS
    target = list(arms)[-1]
    bases = list(arms)[:-1]
    version = "V4" if v4 else "V3" if v3 else "V2"
    scope = ("The formatter was frozen before the new dictations were written. " if v3 or v4 else
             "Cases were inspected during formatter development before live scoring. ")
    def call(c, arm):
        return answers[c["id"] + "/" + arm]

    def passed(c, arm):
        a = call(c, arm)
        return a["finish"] == "stop" and a["text"].strip() == c["expected"]

    def success(rows, arm):
        return sum(passed(c, arm) for c in rows)

    def rate(rows, arm):
        n = success(rows, arm)
        return f"{n}/{len(rows)} ({n/len(rows):.0%})"

    def format_ms(c, arm):
        return c["formats"].get(arm, {}).get("ms", 0)

    def timing(arm, rows):
        calls = [call(c, arm) for c in rows]
        times = [(a["ms"]+format_ms(c, arm))/1000 for c, a in zip(rows, calls)]
        return [arms[arm], *(f"{mean(r[k] for r in calls):.1f}" for k in ("input","output")),
                f"{mean(format_ms(c,arm) for c in rows):.2f}", f"{mean(times):.3f}",
                f"{median(times):.3f}", f"{sorted(times)[math.ceil(.95*len(times))-1]:.3f}",
                sum(a["finish"] != "stop" for a in calls), sum(a["attempts"] > 1 for a in calls)]

    def quality(rows, base, arm, m):
        return [result(votes, c["id"], base, arm, m) for c in rows]

    groups = {cat: [c for c in cases if c["category"] == cat] for cat in sorted({c["category"] for c in cases})}
    n = len(cases)
    lengths = [len(c["raw"].split()) for c in cases]
    out = [f"# {arms[target]} on extreme dictation",
           f"{n} synthetic English run-ons of {min(lengths)}–{max(lengths)} words each. "
           f"One scored response per arm and prompt from `{ANSWER}`. All API calls used temperature zero.",
           "## Exact task completion",
           "Every speaker explicitly requested a precise, short response. A pass requires the entire response "
           "to match the answer key after trimming outer whitespace. Extra text, altered case, wrong punctuation, "
           "a wrong answer or a truncated completion fails. No partial credit. Only the judges saw the key.",
           table(["Category", *arms.values()], [[cat, *[rate(rows, a) for a in arms]]
                                              for cat, rows in [("All", cases), *groups.items()]])]
    paired = []
    p = {}
    for base in bases:
        wins = sum(passed(c,target) and not passed(c,base) for c in cases)
        losses = sum(passed(c,base) and not passed(c,target) for c in cases)
        delta = wins - losses
        original = success(cases, base)
        relative = f"{delta/original:+.1%}" if original else "undefined"
        p[base] = sign_p(wins, losses)
        paired.append([arms[base],wins,losses,n-wins-losses, f"{100*delta/n:+.1f}",relative, f"{p[base]:.4f}"])
    adjusted = holm(p)
    out += [table([version+" vs","New passes","Lost passes","Unchanged","Point change","Relative change","Exact p","Holm p"],
                  [row+[f"{adjusted[b]:.4f}"] for row,b in zip(paired,bases)]),
            "Relative change divides the net gain in passes by baseline passes. The percentage-point difference "
            "divides it by all prompts. The exact two-sided paired test uses only changed outcomes, with Holm "
            "adjustment across the reported comparisons. One case moves the overall score by five points. "
            "This is a small development benchmark. " + scope +
            "It cannot establish an improvement on arbitrary prompts or other models.",
            "## Content and cost",
            "The byte test removes only recorded headings and rejoins contiguous spans with the original space. "
            "It is intentionally stricter than the token graph. A capitalization change can fail the byte test. "
            "The independent graph checks ordered tokens with recorded presentation cues and apostrophes. "
            "The production validator remains enabled. No vocabulary substitutions or boosters were configured."]
    content = []
    for arm in list(arms)[1:]:
        rows = [c["formats"][arm] for c in cases]
        rejected = sum(r["outcome"] == "rejectedByValidation" for r in rows)
        content.append([arms[arm],sum(c["raw"] != r["text"] for c,r in zip(cases,rows)),
                        sum(lossless(c["raw"],r) for c,r in zip(cases,rows)),sum(r["graph_pass"] for r in rows),
                        f"{rejected}/{n}",sum(r["outcome"] == "rawFallback" for r in rows)])
    out += [table(["Mode", "Changed", "Exact recovery", "Graph pass", "Rejected", "Other fallback"],content),
            table(["Mode","Mean in","Mean out","Local ms","Mean s","Median s","P95 s","Capped","Retried"],
                  [timing(a,cases) for a in arms]),
            "Tokens are provider counts. Time adds local formatting and the API call through decoding, including "
            "retries. It excludes transcription, compilation, queueing and judging. P95 uses nearest rank.",
            "## Blind comparisons",
            "Each judge saw the original request, the answer key and two anonymous answers in both orders. "
            "W/T/L counts only consistent challenger wins, ties and losses. Unstable includes conflicting "
            "orders and tie-versus-preference. Invalid pairs are separate. A tie can mean both answers failed. "
            "These preferences do not change the exact scores."]
    for m in JUDGES:
        out += [f"### {m}", table(["Category","Challenger","Baseline","W/T/L","Consistent","Unstable","Invalid"],
            [[cat,arms[arm],arms[base],*describe(quality(rows,base,arm,m))]
             for cat,rows in [("All",cases),*groups.items()] for base,arm in comparisons(arms)])]
    agreement = []
    for base,arm in comparisons(arms):
        pairs = list(zip(*(quality(cases,base,arm,m) for m in JUDGES)))
        stable = [(a,b) for a,b in pairs if a in "WTL" and b in "WTL"]
        agreement.append([arms[arm],arms[base],len(stable),sum(a!=b for a,b in stable),
                          sum({a,b}=={"W","L"} for a,b in stable),n-len(stable)])
    out += ["### Cross-model disagreement",table(["Challenger","Baseline","Both stable","Disagree","Opposite winners","Other"],agreement),
            "## Identical-request repeats",
            "The first case of each category was repeated for each answer arm. Judge probes repeated the same "
            f"order on every fifth raw-versus-{arms['B']} case. These additional calls are excluded from primary scores."]
    reps = []
    for a in arms:
        repeats = [(answers[k[:-7]],v) for k,v in answers.items() if k.endswith("/"+a+"/repeat")]
        reps.append([arms[a],len(repeats),sum(x["text"]==y["text"] for x,y in repeats),"—"])
    for m in JUDGES:
        repeats = [(votes[k[:-7]],v) for k,v in votes.items() if k.endswith("/repeat") and v["model"]==m]
        reps.append([m,len(repeats),sum(x["text"]==y["text"] for x,y in repeats),
                     sum(verdict(x)==verdict(y)!="?" for x,y in repeats)])
    out += [table(["Mode or judge","Repeats","Exact text","Same valid vote"],reps),
            "## Per-case results",table(["ID","Category","Words",*arms.values()],
                [[c["id"],c["category"],len(c["raw"].split()),*["Pass" if passed(c,a) else "Fail" for a in arms]] for c in cases])]
    out += ["## Costs and validation by category",
            table(["Category","Mode","Mean in","Mean out","Local ms","Mean s","Median s","P95 s","Capped","Retried"],
                  [[cat, *timing(a,rows)] for cat,rows in groups.items() for a in arms]),
            table(["Category","Mode","Rejected","Other fallback","Graph failures"],
                  [[cat,arms[a],f"{sum(r['outcome']=='rejectedByValidation' for r in samples)}/{len(rows)}",
                    sum(r["outcome"]=="rawFallback" for r in samples),sum(not r["graph_pass"] for r in samples)]
                   for cat,rows in groups.items() for a in list(arms)[1:] for samples in [[c["formats"][a] for c in rows]]])]
    if v4:
        def route(c):
            row = c["formats"]["D"]
            if row["text"] == c["raw"]:
                return "Unchanged"
            return "XML" if row["added"] else "Paragraphs"
        out += ["## Adaptive routing",
                table(["Route","Cases",*arms.values()],
                      [[name, ", ".join(c["id"] for c in rows), *[rate(rows,a) for a in arms]]
                       for name in ("XML","Paragraphs","Unchanged")
                       for rows in [[c for c in cases if route(c) == name]] if rows]),
                "The route depends on the input. Comparing these groups cannot isolate the effect of XML."]
    examples = ["# All prompts and live responses", "The primary score checks the complete answer after trimming outer whitespace."]
    for c in cases:
        examples.append(f"## {c['id']} · {c['category']}")
        examples.append("Expected answer — `" + c["expected"] + "`")
        for arm, name in arms.items():
            status = "Pass" if passed(c,arm) else "Fail"
            examples += [f"### {name} · {status}", "````text\n" + c["prompts"][arm] + "\n````",
                         "Answer", "````text\n" + call(c,arm)["text"] + "\n````"]
    (folder/"examples.md").write_text("\n\n".join(examples)+"\n")
    with (folder/"scores.csv").open("w",newline="") as stream:
        writer=csv.writer(stream)
        writer.writerow(["case","category","arm","exact_pass","input_tokens","output_tokens","total_ms","outcome","graph_pass","lossless"])
        for c in cases:
            for a in arms:
                r=call(c,a)
                fmt=c["formats"].get(a,{})
                writer.writerow([c["id"],c["category"],arms[a],int(passed(c,a)),r["input"],r["output"],
                                 round(r["ms"]+format_ms(c,a),2),fmt.get("outcome","raw"),fmt.get("graph_pass",True),
                                 a=="A" or lossless(c["raw"],fmt)])
    with (folder/"pairs.csv").open("w",newline="") as stream:
        writer=csv.writer(stream)
        writer.writerow(["case","base","challenger",*JUDGES])
        for c in cases:
            for base,arm in comparisons(arms):
                writer.writerow([c["id"],arms[base],arms[arm],*[result(votes,c["id"],base,arm,m) for m in JUDGES]])
    (folder/"metrics.md").write_text("\n\n".join(out)+"\n")
    print(out[4])
