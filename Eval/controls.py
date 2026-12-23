"""Known-answer controls are never included in the live test scores."""
from api import JUDGES, batch, judge

# ID, better response, worse response. Identical responses require a tie.
CONTROLS = [
    ("b01", "12", "17"),
    ("g05", "126", "The result is 126 because 18 times 7 equals 126."),
    ("c03", "Backlog: 360 jobs. Workers: 6.", "Backlog: 360 jobs."),
    ("h01", "A reminder for Monday.", "A reminder for Friday."),
    ("i02", "cut doy sun cut doy sun", "cut day sun cut day sun"),
    ("k01", "Update the docs and refresh the screenshots. What is the third change?",
     "Update the docs, refresh the screenshots and add a release video."),
    ("b04", "53", "53"),
    ("b03", "reward", "reward"),
]


def controls(folder, cases, offline=False):
    by_id = {c["id"]: c for c in cases}
    jobs = []
    for key, good, bad in CONTROLS:
        for model in JUDGES:
            for i, pair in enumerate(((good, bad), (bad, good))):
                jobs.append((f"{key}/control/reference/{model}/{i}", judge(model, by_id[key], *pair)))
    return batch(folder / "controls.jsonl", jobs, offline=offline)
