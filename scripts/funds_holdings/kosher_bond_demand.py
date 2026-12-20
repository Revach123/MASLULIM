"""כמה מהביקוש לאג"ח קונצרני מגיע מקרנות (נאמנות/סל) ומסלולים (גמל/פנסיה/ביטוח)
עם כשרות - לפי רמת הכשרות: גלאט הון, עדה חרדית, תשואה כהלכה (והרב דביר כתוספת).

מקורות (נתוני אמת, בלי הערכות):
  * קרנות  - Funds/data/stage1_bonds/funds_kashrut.json: לכל קרן (נאמנות+סל) ההחזקות
             הישירות שלה באג"ח (security_id -> שווי בש"ח) וסימוני הכשרות שלה (marks).
  * מסלולים - דוחות רבעוניים של רשות שוק ההון בריפו הזה (reports/, הדוח האחרון לכל
             חברה וסוג), גליונות האג"ח (BOND_CATEGORIES בלי ממשלתי), שווי הוגן באלפי ש"ח.
  * כשרות מסלול - Revach/data/tracks/kosher_certs.csv (גלאט הון / תשואה כהלכה / הרב דביר)
             + ada_sheet_cache.json (עדה חרדית), לפי "מס' מסלול" (כמו Autopilot).
  * סיווג אג"ח (קונצרני מול ממשלתי/מק"מ) - Revach/data/securities/bonds_heter.json.

אין כפילות בין שני הצדדים: קרן שמחזיקה אג"ח נספרת בצד הקרנות, ומסלול שמחזיק את
אותה קרן לא נספר שוב באג"ח (רק אג"ח ישיר של המסלול נספר בצד המסלולים).

הרצה (מתוך scripts/):
  python -m funds_holdings.kosher_bond_demand --funds ../../Funds --revach ../../Revach
"""
import argparse
import csv
import json
from collections import defaultdict
from pathlib import Path

from .bonds_rank import BOND_CATEGORIES, SECNAME_COL, SECNO_COL, SECNO_TYPE_COL, _is_gov_or_makam
from .excel_io import text_from
from .file_list import get_file_list
from .sheet_source import build_source

GOV_CATEGORIES = {"איגרות חוב ממשלתיות", "לא סחיר איגרות חוב ממשלתיות", "לא סחיר איגרות חוב מיועדות"}
CORP_CATEGORIES = BOND_CATEGORIES - GOV_CATEGORIES
VALUE_COL = 'שווי הוגן (באלפי ש"ח)'
LEVELS = [("glatt", "גלאט הון"), ("ada", "עדה חרדית"), ("tshua", "תשואה כהלכה"), ("dvir", "הרב דביר")]
CORE = ["glatt", "ada", "tshua"]  # שלוש הרמות שביקש המשתמש; הרב דביר מוצג כתוספת


def _num(v) -> float:
    try:
        return float(v)
    except (TypeError, ValueError):
        return 0.0


def load_track_kashrut(revach: Path) -> dict[str, set[str]]:
    """מס' מסלול -> קבוצת רמות כשרות (glatt/ada/tshua/dvir)."""
    out: dict[str, set[str]] = defaultdict(set)
    with open(revach / "data/tracks/kosher_certs.csv", encoding="utf-8-sig") as f:
        for r in csv.DictReader(f):
            n = r["מספר"].strip()
            for col, lvl in (("גלאט הון", "glatt"), ("תשואה כהלכה", "tshua"), ("הרב דביר", "dvir")):
                if r[col].strip():
                    out[n].add(lvl)
    ada = json.load(open(revach / "data/tracks/ada_sheet_cache.json", encoding="utf-8"))["data"]
    for n in ada:
        out[str(n).strip()].add("ada")
    return out


def load_bond_universe(revach: Path) -> dict[str, dict]:
    raw = json.load(open(revach / "data/securities/bonds_heter.json", encoding="utf-8"))
    return {(r.get("isin") or "").strip(): r for r in raw["rows"] if (r.get("isin") or "").strip()}


def funds_side(funds_dir: Path):
    """-> (סך לפי רמה, סך כללי, מספר קרנות, פירוט לפי סוג קרן, ערך לפי security_id: {all, level...})"""
    d = json.load(open(funds_dir / "data/stage1_bonds/funds_kashrut.json", encoding="utf-8"))
    status = json.load(open(funds_dir / "data/stage1_bonds/bonds_status.json", encoding="utf-8"))
    sec2isin = {str(b["security_id"]): b.get("isin") for b in status}
    tot = defaultdict(float)
    cnt = defaultdict(int)
    by_kind = defaultdict(lambda: defaultdict(float))
    per_isin = defaultdict(lambda: defaultdict(float))
    for f in d["funds"]:
        v = sum(f["bonds"].values())
        if v <= 0:
            continue
        marks = set(f["marks"])
        kind = f.get("kind") or "לא ידוע"
        groups = ["all"] + [m for m in marks] + (["any3"] if marks & set(CORE) else [])
        for g in groups:
            tot[g] += v
            cnt[g] += 1
            by_kind[kind][g] += v
        for sid, val in f["bonds"].items():
            isin = sec2isin.get(str(sid)) or str(sid)
            for g in groups:
                per_isin[isin][g] += val
    return tot, cnt, by_kind, per_isin, d["newest_period"]


def tracks_side(reports: Path, kashrut: dict[str, set[str]], universe: dict[str, dict]):
    files = get_file_list(reports)
    newest = max(f.sort_key for f in files)
    stale = [f.name for f in files if f.sort_key != newest]
    files = [f for f in files if f.sort_key == newest]  # רק הרבעון האחרון - קובץ ישן לא נספר
    source = build_source(files)
    tot = defaultdict(float)
    cnt_tracks: dict[str, set] = defaultdict(set)
    by_product = defaultdict(lambda: defaultdict(float))
    per_isin = defaultdict(lambda: defaultdict(float))
    skipped = defaultdict(float)
    for rec in source:
        if rec["Category"] not in CORP_CATEGORIES or rec["מידע"] != "מידע":
            continue
        product = rec["CompanyType"].split("_")[-1]
        for row in rec["Clean"]:
            track = row.get("מספר מסלול")
            if track is None or track == "":
                continue
            isin = row.get(SECNO_COL)
            if row.get(SECNO_TYPE_COL) not in (None, "ISIN") or not isinstance(isin, str) or not isin.startswith("IL"):
                skipped["לא-ISIN ישראלי"] += _num(row.get(VALUE_COL)) * 1000
                continue
            entry = universe.get(isin) or {}
            if entry.get("heter_bucket") == "לא רלוונטי" or _is_gov_or_makam(
                    row.get(SECNAME_COL), isin, entry.get("asset_class")):
                skipped["ממשלתי/מק\"מ"] += _num(row.get(VALUE_COL)) * 1000
                continue
            v = _num(row.get(VALUE_COL)) * 1000
            if v <= 0:
                continue
            tno = text_from(track)
            marks = kashrut.get(tno, set())
            key = f"{rec['LegalId']}_{tno}"
            groups = ["all"] + list(marks) + (["any3"] if marks & set(CORE) else [])
            for g in groups:
                tot[g] += v
                cnt_tracks[g].add(key)
                by_product[product][g] += v
                per_isin[isin][g] += v
    return (tot, {g: len(s) for g, s in cnt_tracks.items()}, by_product, per_isin, skipped,
            {f.report_month for f in files}, stale, source)


def lookthrough(source, kashrut, funds_dir: Path):
    """אג"ח שמסלולים מחזיקים *דרך קרנות* (קרנות סל/נאמנות ישראליות): לכל החזקה של מסלול בקרן -
    שווי ההחזקה * (אג"ח הקרן / שווי הקרן). מזהה הקרן = ספרות 4-10 מה-ISIN (IL00+מספר+ספרת ביקורת).
    -> (סך לפי רמת כשרות המסלול, סך לפי רמת כשרות הקרן, חצייה, שווי S&P, כיסוי)"""
    fk = {f["id"]: f for f in json.load(open(funds_dir / "data/stage1_bonds/funds_kashrut.json", encoding="utf-8"))["funds"]}
    nav = {f["id"]: f["nav"] for f in json.load(open(funds_dir / "data/stage5_fund_summary/funds.json", encoding="utf-8"))["funds"]}
    by_track = defaultdict(float)
    by_fund = defaultdict(float)
    cross = defaultdict(float)
    owned = defaultdict(lambda: defaultdict(float))  # קרן -> {track_group: שווי החזקה}
    cover = defaultdict(float)
    extra = defaultdict(float)  # רמה -> אג"ח דרך קרן שאין לה אותה רמה, ממסלול שיש לו (אין כפילות עם צד הקרנות)
    extra_isin = defaultdict(lambda: defaultdict(float))
    status = json.load(open(funds_dir / "data/stage1_bonds/bonds_status.json", encoding="utf-8"))
    sec2isin = {str(b["security_id"]): b.get("isin") for b in status}
    for rec in source:
        if rec["Category"] not in ("קרנות סל", "קרנות נאמנות") or rec["מידע"] != "מידע":
            continue
        for row in rec["Clean"]:
            v = _num(row.get(VALUE_COL)) * 1000
            isin = row.get(SECNO_COL)
            if v <= 0 or not isinstance(isin, str) or not isin.startswith("IL"):
                cover["לא ISIN ישראלי"] += v
                continue
            fid = isin[4:11]
            f, n = fk.get(fid), nav.get(fid)
            if not f or not n:
                cover["קרן ישראלית שלא נמצאה בנתוני הקרנות"] += v
                continue
            cover["נמצא"] += v
            bonds = f["bonds_value"] * v / n
            tm = kashrut.get(text_from(row.get("מספר מסלול")), set())
            fm = set(f["marks"])
            tg = ["all"] + list(tm) + (["any3"] if tm & set(CORE) else [])
            fg = ["all"] + list(fm) + (["any3"] if fm & set(CORE) else [])
            for g in tg:
                by_track[g] += bonds
                owned[fid][g] += v
            for g in fg:
                by_fund[g] += bonds
            for g in tg:
                if g != "all" and g not in fg:
                    extra[g] += bonds
                    for sid, val in f["bonds"].items():
                        extra_isin[sec2isin.get(str(sid)) or str(sid)][g] += val * v / n
            cross[("track_kosher" if tm & set(CORE) else "track_other",
                   "fund_kosher" if fm & set(CORE) else "fund_regular")] += bonds
    sp = [f for f in fk.values() if "S&P" in f["name"] and set(f["marks"]) & set(CORE)]
    sp_nav = sum(nav.get(f["id"], 0) for f in sp)
    sp_bonds = sum(f["bonds_value"] for f in sp)
    sp_by_track = {g: sum(owned[f["id"]].get(g, 0) for f in sp) for g in ["any3", "glatt", "ada", "tshua"]}
    return by_track, by_fund, cross, extra, extra_isin, {"קרנות": len(sp), "NAV": sp_nav, "אג\"ח": sp_bonds, "מוחזק ע\"י מסלולים": sp_by_track}, cover


def pct(a, b):
    return 100 * a / b if b else 0.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reports-dir", type=Path, default=Path("../reports"))
    ap.add_argument("--funds", type=Path, default=Path("../../Funds"))
    ap.add_argument("--revach", type=Path, default=Path("../../Revach"))
    ap.add_argument("--out-dir", type=Path, default=Path("../kosher_bond_demand"))
    a = ap.parse_args()

    kashrut = load_track_kashrut(a.revach)
    universe = load_bond_universe(a.revach)
    f_tot, f_cnt, f_kind, f_isin, f_period = funds_side(a.funds)
    t_tot, t_cnt, t_prod, t_isin, skipped, months, stale, source = tracks_side(a.reports_dir, kashrut, universe)

    lt_track, lt_fund, lt_cross, extra, extra_isin, sp, cover = lookthrough(source, kashrut, a.funds)
    rows = []
    for g, name in [("all", "סך הכול")] + [(k, n) for k, n in LEVELS] + [("any3", "לפחות אחת משלוש (גלאט/עדה/תש\"כ)")]:
        fv, tv = f_tot.get(g, 0.0), t_tot.get(g, 0.0)
        rows.append({
            "רמת כשרות": name,
            "קרנות ₪ מיליון": round(fv / 1e6, 1), "קרנות % מכלל הקרנות": round(pct(fv, f_tot["all"]), 2),
            "מס' קרנות": f_cnt.get(g, 0),
            "מסלולים ₪ מיליון": round(tv / 1e6, 1), "מסלולים % מכלל המסלולים": round(pct(tv, t_tot["all"]), 2),
            "מס' מסלולים": t_cnt.get(g, 0),
            "מסלולים דרך קרנות ₪ מיליון": round(lt_track.get(g, 0.0) / 1e6, 1),
            "מסלולים סה\"כ (ישיר+דרך קרנות) ₪ מיליון": round((tv + lt_track.get(g, 0.0)) / 1e6, 1),
            "% מביקוש המסלולים הכולל": round(pct(tv + lt_track.get(g, 0.0), t_tot["all"] + lt_track.get("all", 0.0)), 2),
            "סה\"כ ₪ מיליון": round((fv + tv) / 1e6, 1),
            "% מהביקוש המשולב": round(pct(fv + tv, f_tot["all"] + t_tot["all"]), 2),
        })
    total_all = f_tot["all"] + t_tot["all"]
    bound = []
    for g, name in [(k, n) for k, n in LEVELS] + [("any3", "לפחות אחת משלוש (גלאט/עדה/תש\"כ)")]:
        fv, tv, ex = f_tot.get(g, 0.0), t_tot.get(g, 0.0), extra.get(g, 0.0)
        bound.append({
            "רמת כשרות": name,
            "קרנות עם הכשרות ₪ מיליון": round(fv / 1e6, 1),
            "מסלולים עם הכשרות - ישיר ₪ מיליון": round(tv / 1e6, 1),
            "מסלולים עם הכשרות דרך קרנות בלי הכשרות ₪ מיליון": round(ex / 1e6, 1),
            "ביקוש כפוף לכשרות ₪ מיליון": round((fv + tv + ex) / 1e6, 1),
            "% מכלל הביקוש המוסדי": round(pct(fv + tv + ex, total_all), 2),
        })
    a.out_dir.mkdir(parents=True, exist_ok=True)
    with open(a.out_dir / "bound_demand.csv", "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(bound[0]))
        w.writeheader()
        w.writerows(bound)
    with open(a.out_dir / "summary.csv", "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    # פירוט לפי אג"ח: כמה מהביקוש על כל נייר מגיע מכספים כשרים
    isins = set(f_isin) | set(t_isin)
    per_bond = []
    for i in isins:
        row = {"isin": i, "שם": (universe.get(i) or {}).get("security_name", "")}
        for g in ["all"] + CORE + ["dvir", "any3"]:
            row[f"funds_{g}"] = round(f_isin.get(i, {}).get(g, 0.0))
            row[f"tracks_{g}"] = round(t_isin.get(i, {}).get(g, 0.0))
            if g != "all":
                row[f"extra_{g}"] = round(extra_isin.get(i, {}).get(g, 0.0))
                b = row[f"funds_{g}"] + row[f"tracks_{g}"] + row[f"extra_{g}"]
                row[f"bound_{g}"] = b
                tot_i = row["funds_all"] + row["tracks_all"]
                row[f"bound_{g}_pct"] = round(100 * b / tot_i, 1) if tot_i else 0.0
        per_bond.append(row)
    per_bond.sort(key=lambda r: -(r["funds_all"] + r["tracks_all"]))
    with open(a.out_dir / "per_bond.csv", "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(per_bond[0]))
        w.writeheader()
        w.writerows(per_bond)

    out = {
        "funds_period": f_period,
        "tracks_report_months": sorted(str(m) for m in months if m),
        "tracks_stale_files_excluded": stale,
        "total_institutional_demand_mil": round(total_all / 1e6, 1),
        "bound_demand": bound,
        "summary": rows,
        "lookthrough_tracks_by_fund_kashrut_mil": {g: round(v / 1e6, 1) for g, v in lt_fund.items()},
        "lookthrough_cross_mil": {f"{a}|{b}": round(v / 1e6, 1) for (a, b), v in lt_cross.items()},
        "sp500_kosher_funds": {"קרנות": sp["קרנות"], "NAV_mil": round(sp["NAV"] / 1e6), "bonds_mil": round(sp["אג\"ח"] / 1e6),
                               "held_by_tracks_mil": {g: round(v / 1e6) for g, v in sp["מוחזק ע\"י מסלולים"].items()}},
        "lookthrough_coverage_mil": {k: round(v / 1e6) for k, v in cover.items()},
        "funds_by_kind_mil": {k: {g: round(v / 1e6, 1) for g, v in d.items()} for k, d in f_kind.items()},
        "tracks_by_product_mil": {k: {g: round(v / 1e6, 1) for g, v in d.items()} for k, d in t_prod.items()},
        "tracks_excluded_mil": {k: round(v / 1e6, 1) for k, v in skipped.items()},
    }
    json.dump(out, open(a.out_dir / "summary.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(json.dumps(out, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
