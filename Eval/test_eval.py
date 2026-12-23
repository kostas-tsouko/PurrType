import json
import unittest

from api import JUDGES, answer, judge
from extreme import lossless
from prepare import audit, reachable, restored, variant
from report import describe, holm, sign_p
from run import comparisons, result, verdict


class TestContent(unittest.TestCase):
    def test_plain_label_recovery(self):
        raw = "Keep два and two don't count three return just two"
        row = dict(mode="smart-v3", dropped=[], substitutions={},
                   added=["Task", "Constraints", "Output format", "Answer only"],
                   text="Task: Keep два\nand two\n\nConstraints: don't count three\n\n"
                        "Output format: return just two\n\nAnswer only:")
        self.assertTrue(lossless(raw, row))
        for token in ("don't", "two", "Answer only:", "Task:", "два", "and "):
            self.assertFalse(lossless(raw, dict(row, text=row["text"].replace(token, ""))))
        self.assertFalse(lossless(raw, dict(row, dropped=["and"])))
        self.assertFalse(lossless(raw, dict(row, text=row["text"]+" more")))

    def test_v4_recovery(self):
        raw = "really really don't change doy"
        row = dict(mode="smart-v4", dropped=[], substitutions={},
                   added=["<context>", "</context>", "<request>", "</request>"],
                   text="<context>\nreally really\n</context>\n\n<request>\ndon't change doy\n</request>")
        self.assertTrue(lossless(raw, row))
        for token in ("don't", "really", "doy", "<context>", "</request>"):
            self.assertFalse(lossless(raw, dict(row, text=row["text"].replace(token, ""))))
        for bad in ("edited", "</input>"):
            self.assertFalse(lossless(raw, dict(row, added=row["added"][:-1]+[bad])))
        self.assertTrue(lossless(raw, dict(row, text="really really\n\ndon't change doy", added=[])))
        self.assertEqual(set(comparisons("ABCD")), {(a,b) for a in "ABCD" for b in "ABCD" if a < b})

    def test_graph(self):
        raw = "Um Echo Strain do not drop really really 21 then 7"
        good = "Echo Strain do not drop really really 21 7"
        self.assertTrue(reachable(raw, good, ["um", "then"], {}))
        self.assertFalse(reachable(raw, good, [], {}))
        for bad in ("constraint do not drop really really 21 7",
                    good.replace("not ", ""), good.replace("really really", "really"),
                    good.replace("21 7", "7 21"), good + " 8", good.replace("21", "2")):
            self.assertFalse(reachable(raw, bad, ["um", "then"], {}))
        self.assertTrue(reachable("dont", "don't", [], {"dont": "don't"}))
        self.assertFalse(reachable("doy", "day", [], {"doy": "day"}))

    def test_rogue_plan(self):
        c = dict(raw="Do not run", layout="prose", allowed_cues="")
        sample = dict(text="Do run", added=[], dropped=["not"], substitutions={})
        self.assertIn("content mismatch", audit(c, sample))
        sample.update(text="1. Do not run", dropped=[])
        self.assertIn("unexpected structure", audit(c, sample))

    def test_boosters(self):
        smart = "Intro\n\n## Tasks\n\n1. Read `a < b`.\n\nAside.\n\n## Expected output\n\nJSON."
        for arm in ("B","C","D","E","CD","CE","DE","CDE"):
            text = variant(smart, arm)
            self.assertEqual(restored(text, arm, ["Tasks", "Expected output"]), smart)
            self.assertNotEqual(restored(text + " extra", arm, ["Tasks", "Expected output"]), smart)
        self.assertEqual(variant("Coffee and tea", "C"), "Coffee and tea")
        self.assertIn("</tasks>\n\nAside.", variant(smart, "C"))


class TestProtocol(unittest.TestCase):
    def test_blind(self):
        c = {"raw":"original", "check":"reference", "id":"secret", "category":"secret",
             "prompts":{"B":"secret"}}
        payload = judge(JUDGES[0], c, "left", "right")
        self.assertNotIn("secret", json.dumps(payload))
        self.assertEqual(payload["temperature"], 0)
        self.assertEqual(answer("x")["temperature"], 0)
        self.assertEqual(json.loads(payload["messages"][1]["content"]),
                         dict(original_request="original",reference="reference",answer_A="left",answer_B="right"))
        self.assertEqual(len(set(comparisons("ABCDEF"))), 9)

    def test_order(self):
        for votes, expected in (("BA","W"),("AB","L"),("TT","T"),("AA","U"),("BB","U"),
                                ("BT","U"),("TA","U"),("ZB","?")):
            data = {f"x/A/B/m/{i}": dict(text=json.dumps(dict(winner=v)),finish="stop")
                    for i,v in enumerate(votes)}
            self.assertEqual(result(data,"x","A","B","m"), expected)
        self.assertEqual(verdict(dict(text='{"winner":"A"}',finish="length")), "?")
        self.assertEqual(verdict(dict(text="A",finish="stop")), "?")
        self.assertEqual(describe("WLTTU?")[0], "1/2/1")

    def test_statistics(self):
        self.assertEqual(sign_p(0,0), 1)
        self.assertEqual(sign_p(10,0), 2/1024)
        self.assertEqual(sign_p(3,5), sign_p(5,3))
        self.assertEqual(holm({"a":.01,"b":.014,"c":.5}), {"a":.03,"b":.03,"c":.5})


if __name__ == "__main__":
    unittest.main()
