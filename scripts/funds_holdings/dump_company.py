"""כתיבת נתוני חברה אחת (ברירת מחדל: כלל) מתוצרי הבנייה לתיקיית debug/, לבדיקה לאחר ריצה.

שימוש: python -m scripts.funds_holdings.dump_company --out-dir out --company כלל --track 1534
נכתב: debug/<slug>_index_exposure.json ו-debug/<slug>_holdings_detail.json (כל מסלולי החברה;
--track מוסיף גם מסלול לפי מספר, למקרה ששם החברה חסר ב-tracks).
"""
import argparse
import json
from pathlib import Path


def _match(rec: dict, company: str, tracks: set[str]) -> bool:
    key = str(rec.get("key") or "")
    return company in str(rec.get("company") or "") or key.rsplit("_", 1)[-1] in tracks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", type=Path, default=Path("out"))
    ap.add_argument("--debug-dir", type=Path, default=Path("debug"))
    ap.add_argument("--company", default="כלל")
    ap.add_argument("--slug", default="clal")
    ap.add_argument("--track", action="append", default=[])
    a = ap.parse_args()
    tracks = set(a.track)

    idx = json.load(open(a.out_dir / "index_exposure.json", encoding="utf-8"))
    picked = [r for r in idx if _match(r, a.company, tracks)]
    keys = {r["key"] for r in picked}
    hd = json.load(open(a.out_dir / "holdings_detail.json", encoding="utf-8"))
    if isinstance(hd, dict):
        hd_out = {k: v for k, v in hd.items() if k in keys}
    else:
        hd_out = [r for r in hd if r.get("key") in keys]

    a.debug_dir.mkdir(parents=True, exist_ok=True)
    for name, data in (("index_exposure", picked), ("holdings_detail", hd_out)):
        with open(a.debug_dir / f"{a.slug}_{name}.json", "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
    print(f"[dump_company] {len(picked)} מסלולים של '{a.company}' -> {a.debug_dir}/")


if __name__ == "__main__":
    main()
