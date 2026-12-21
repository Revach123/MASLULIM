"""פאנל תשואות אג"ח לפי רבעון, מדוחות המסלולים (reports/<שנה>Q<רבעון>/).

לכל רבעון ולכל ISIN: תשואה לפדיון ומח"מ ממוצעים משוקללי שווי (כל המסלולים שמחזיקים),
הצמדה, דירוג, מנפיק, ענף, שווי מוחזק. גם אג"ח ממשלתיות (לבניית עקום ללא סיכון).
פלט: out/bond_panel.csv (corp) ו-out/gov_panel.csv.

הרצה (מתוך scripts/): python -m funds_holdings.bond_yield_panel --reports-root ../reports --out-dir ../kosher_bond_demand
"""
import argparse
import csv
from collections import Counter, defaultdict
from pathlib import Path

from .file_list import get_file_list
from .sheet_source import build_source

VAL = 'שווי הוגן (באלפי ש"ח)'


def _f(v):
    return float(v) if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def extract_quarter(qdir: Path):
    files = get_file_list(qdir)
    source = build_source(files)
    corp, gov = defaultdict(lambda: defaultdict(float)), defaultdict(lambda: defaultdict(float))
    meta = defaultdict(lambda: defaultdict(Counter))
    for rec in source:
        cat = rec["Category"]
        if rec["מידע"] != "מידע" or cat not in ("איגרות חוב", "איגרות חוב ממשלתיות"):
            continue
        tgt = corp if cat == "איגרות חוב" else gov
        for row in rec["Clean"]:
            isin = row.get("מספר נייר ערך")
            v, y, d = _f(row.get(VAL)), _f(row.get("תשואה לפדיון")), _f(row.get('מח"מ'))
            if not isinstance(isin, str) or not isin.startswith("IL") or not v or v <= 0 or y is None or d is None:
                continue
            a = tgt[isin]
            a["v"] += v
            a["vy"] += v * y
            a["vd"] += v * d
            a["n"] += 1
            for k, col in (("name", "שם נייר ערך"), ("link", "מאפיין עיקרי"), ("rating", "דירוג"),
                           ("issuer", "מספר מנפיק"), ("issuer_name", "שם מנפיק"), ("sector", "ענף מסחר"),
                           ("scale", "סטאטוס סחירות")):
                x = row.get(col)
                if x not in (None, ""):
                    meta[(tgt is gov, isin)][k][str(x)] += 1
    return corp, gov, meta


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reports-root", type=Path, default=Path("../reports"))
    ap.add_argument("--out-dir", type=Path, default=Path("../kosher_bond_demand"))
    a = ap.parse_args()
    a.out_dir.mkdir(parents=True, exist_ok=True)
    fields = ["quarter", "isin", "name", "link", "rating", "issuer", "issuer_name", "sector", "value_k",
              "ytm", "duration", "n_pos"]
    with open(a.out_dir / "bond_panel.csv", "w", encoding="utf-8-sig", newline="") as fc, \
            open(a.out_dir / "gov_panel.csv", "w", encoding="utf-8-sig", newline="") as fg:
        wc, wg = csv.DictWriter(fc, fields), csv.DictWriter(fg, fields)
        wc.writeheader()
        wg.writeheader()
        for qdir in sorted(p for p in a.reports_root.iterdir() if p.is_dir()):
            if len(list(qdir.glob("*.xlsx"))) < 50:
                continue  # רבעון חלקי
            corp, gov, meta = extract_quarter(qdir)
            for is_gov, data, w in ((False, corp, wc), (True, gov, wg)):
                for isin, x in data.items():
                    m = meta[(is_gov, isin)]
                    top = lambda k: m[k].most_common(1)[0][0] if m[k] else ""
                    w.writerow({"quarter": qdir.name, "isin": isin, "name": top("name"), "link": top("link"),
                                "rating": top("rating"), "issuer": top("issuer"), "issuer_name": top("issuer_name"),
                                "sector": top("sector"), "value_k": round(x["v"], 3),
                                "ytm": round(x["vy"] / x["v"], 6), "duration": round(x["vd"] / x["v"], 4),
                                "n_pos": int(x["n"])})
            print(qdir.name, len(corp), len(gov), flush=True)


if __name__ == "__main__":
    main()
