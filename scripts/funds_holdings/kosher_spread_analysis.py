"""האם הת"ע / כשרות מורידים את מרווח האג"ח של המנפיק? בדיקה אקונומטרית על נתוני אמת.

קלט:
  * bond_panel.csv / gov_panel.csv - תשואה לפדיון, מח"מ, דירוג, הצמדה לכל אג"ח בכל רבעון 2024Q1-2026Q3
    (bond_yield_panel.py, מדוחות המסלולים).
  * Revach/data/securities/site_table.json - סטטוס הת"ע לכל אג"ח, תאריך אישור ההיתר של המנפיק, עדה.
  * per_bond.csv - חלק הביקוש הכפוף לכשרות לכל אג"ח (kosher_bond_demand.py), נכון לרבעון האחרון.

שיטה:
  1. מרווח = תשואה לפדיון פחות עקום ממשלתי (פולינום דרגה 3 במח"מ, משוקלל שווי, בנפרד לכל רבעון
     ולכל סוג הצמדה: צמוד מדד / לא צמוד), נמדד בנקודות בסיס.
  2. אג"ח ש"ח בלבד (צמוד מדד / לא צמוד), בלי המרה / מט"ח, תשואה 0-25%, מח"מ 0.25-15, שווי >= 5 מיליון ש"ח.
  3. ארבע אמידות:
     A. חתך רוחב רבעון אחרון - מרווח על "זכאי להת"ע" / "ברשימת עדה", עם בקרות לדירוג, הצמדה, מח"מ, גודל, ענף.
     B. אירוע (DiD מדורג) - אותו נייר לפני/אחרי תאריך אישור ההיתר של המנפיק, מול אג"ח שלא קיבלו הת"ע,
        עם אפקט קבוע לנייר + רבעון×דירוג + רבעון×הצמדה. שגיאות מקובצות לפי מנפיק.
     C. מינון-תגובה - מרווח על חלק הביקוש הכפוף לכשרות, עם אפקט קבוע למנפיק (השוואה בין סדרות של אותו מנפיק).
     D. חוסן: רק אג"ח שקיבלו היתר (אין ביקורת "לא זכאי"), ורק מדורגות.

הרצה (מתוך scripts/): python -m funds_holdings.kosher_spread_analysis --revach ../../Revach
"""
import argparse
import json
import re
from pathlib import Path

import numpy as np
import pandas as pd
import statsmodels.formula.api as smf

SCALE = ["AAA", "AA+", "AA", "AA-", "A+", "A", "A-", "BBB+", "BBB", "BBB-", "BB+", "BB", "BB-", "B+", "B", "B-"]
MOODY = {"AAA": "AAA", "AA1": "AA+", "AA2": "AA", "AA3": "AA-", "A1": "A+", "A2": "A", "A3": "A-",
         "BAA1": "BBB+", "BAA2": "BBB", "BAA3": "BBB-", "BA1": "BB+", "BA2": "BB", "BA3": "BB-", "B1": "B+", "B2": "B", "B3": "B-"}
GROUP = {"AAA": "AAA", "AA+": "AA", "AA": "AA", "AA-": "AA", "A+": "A", "A": "A", "A-": "A",
         "BBB+": "BBB", "BBB": "BBB", "BBB-": "BBB"}
LINKS = {"צמוד למדד המחירים לצרכן": "idx", "לא צמוד למדד המחירים לצרכן": "nom"}


def notch(r) -> str:
    if not isinstance(r, str):
        return "NR"
    t = re.sub(r"\.IL$", "", r.upper().replace(" ", ""))
    t = re.sub(r"^IL", "", t)
    t = MOODY.get(t, t)
    return t if t in SCALE else "NR"


def qend(q: str) -> pd.Timestamp:
    return pd.Timestamp(int(q[:4]), 3 * int(q[5]), 1) + pd.offsets.MonthEnd(0)


def gov_curve(gov: pd.DataFrame):
    """(רבעון, הצמדה) -> פונקציה מח"מ -> תשואה ממשלתית."""
    curves, rmse = {}, {}
    for q, sub in gov.groupby("quarter"):
        for link in ("idx", "nom"):
            is_idx = sub.link.str.contains("צמוד למדד")
            s = sub[is_idx] if link == "idx" else sub[~is_idx & ~sub.link.str.contains("מט")]
            s = s[(s.ytm > -0.02) & (s.ytm < 0.15) & (s.duration > 0) & (s.duration <= 15)]
            if len(s) < 8:
                continue
            w = np.sqrt(s.value_k.values)
            co = np.polyfit(s.duration.values, s.ytm.values, 3, w=w)
            lo, hi = s.duration.min(), s.duration.max()
            curves[(q, link)] = (co, lo, hi)
            rmse[(q, link)] = float(np.sqrt(np.average((np.polyval(co, s.duration) - s.ytm) ** 2, weights=s.value_k)))
    return curves, rmse


def build(panel_dir: Path, revach: Path) -> pd.DataFrame:
    c = pd.read_csv(panel_dir / "bond_panel.csv")
    g = pd.read_csv(panel_dir / "gov_panel.csv")
    curves, rmse = gov_curve(g)
    c["lk"] = c.link.map(LINKS)
    c = c[c.lk.notna() & c.ytm.between(0, 0.25) & c.duration.between(0.25, 15) & (c.value_k >= 5000)].copy()
    c["curve"] = [np.polyval(curves[(q, l)][0], min(max(d, curves[(q, l)][1]), curves[(q, l)][2]))
                  if (q, l) in curves else np.nan for q, l, d in zip(c.quarter, c.lk, c.duration)]
    c["spread"] = (c.ytm - c.curve) * 1e4
    c = c[c.spread.between(-200, 1500)].copy()
    c["rating_notch"] = c.rating.map(notch)
    c["rgroup"] = c.rating_notch.map(lambda x: GROUP.get(x, "BB-or-NR" if x != "NR" else "NR"))
    c["ytm_bps"] = c.ytm * 1e4
    c["dbin"] = pd.cut(c.duration, [0, 1, 2, 3, 4, 6, 15], labels=False).astype(str)
    c["qld"] = c.quarter + "_" + c.lk + "_" + c.dbin
    c["dur2"] = c.duration ** 2
    c["lsize"] = np.log(c.value_k)
    c["qe"] = c.quarter.map(qend)
    st = pd.DataFrame(json.load(open(revach / "data/securities/site_table.json", encoding="utf-8"))["rows"])
    st = st[st["isin"].astype(bool)].drop_duplicates("isin")
    st["approval"] = pd.to_datetime(st.approval_date, errors="coerce")
    st = st[["isin", "security_type", "heter_iska", "heter_basis", "approval", "issue_date", "ada_approved", "corporate_no"]]
    c = c.merge(st, on="isin", how="inner")
    c["elig"] = c.heter_iska.isin(["פרטי", "כללי"]).astype(int)
    c["ada"] = (c.ada_approved == "כן").astype(int)
    c["issuer_id"] = c.corporate_no.fillna(c.issuer.astype(str)).astype(str)
    c.attrs["curve_rmse_bps"] = {f"{k[0]}_{k[1]}": round(v * 1e4, 1) for k, v in rmse.items()}
    return c


def fmt(res, names):
    out = {}
    for n in names:
        if n in res.params.index:
            out[n] = {"coef_bps": round(float(res.params[n]), 1), "se": round(float(res.bse[n]), 1),
                      "t": round(float(res.tvalues[n]), 2), "p": round(float(res.pvalues[n]), 3)}
    out["n_obs"] = int(res.nobs)
    return out


def cl(df):
    return {"cov_type": "cluster", "cov_kwds": {"groups": pd.factorize(df.issuer_id)[0]}}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--panel-dir", type=Path, default=Path("../kosher_bond_demand"))
    ap.add_argument("--revach", type=Path, default=Path("../../Revach"))
    a = ap.parse_args()
    c = build(a.panel_dir, a.revach)
    R = {"curve_fit_rmse_bps": c.attrs["curve_rmse_bps"], "bonds": int(c["isin"].nunique()), "obs": len(c),
         "quarters": sorted(c.quarter.unique().tolist()),
         "spread_mean_bps_by_group": c.groupby("elig").spread.mean().round(1).to_dict()}

    c["bond"] = c["isin"]
    # A. חתך רוחב - רבעון אחרון, ואחר כך כל הרבעונים (קבוצת רבעון)
    last = c[c.quarter == c.quarter.max()]
    for lbl, df in (("last_quarter", last), ("pooled_all_quarters", c)):
        f = "spread ~ elig + ada + lsize + duration + dur2 + C(rating_notch) + C(lk) + C(sector)" + \
            ("" if lbl == "last_quarter" else " + C(quarter)")
        r = smf.ols(f, df).fit(**cl(df))
        R[f"A_crosssection_{lbl}"] = fmt(r, ["elig", "ada"])
        r2 = smf.ols(f.replace(" + C(sector)", ""), df[df.rating_notch != "NR"]).fit(**cl(df[df.rating_notch != "NR"]))
        R[f"A_crosssection_{lbl}_rated_only_no_sector"] = fmt(r2, ["elig", "ada"])

    # B. אירוע - אישור היתר
    c["bond"] = c["isin"]
    c["k"] = (c.qe.dt.year * 4 + (c.qe.dt.month - 1) // 3) - (c.approval.dt.year * 4 + (c.approval.dt.month - 1) // 3)
    first_q, last_q = c.qe.min(), c.qe.max()
    treated = (c.elig == 1) & c.approval.between(first_q + pd.Timedelta(days=1), last_q)
    never = c.elig == 0
    not_yet = (c.elig == 1) & (c.approval > last_q)
    always = (c.elig == 1) & (c.approval <= first_q)
    c["grp"] = np.select([treated, never, not_yet, always], ["treated", "never", "not_yet", "always"], "unknown_date")
    R["B_group_bonds"] = c.groupby("grp")["isin"].nunique().to_dict()
    d = c[c.grp.isin(["treated", "never", "not_yet"])].copy()
    d["post"] = ((d.grp == "treated") & (d.k >= 0)).astype(int)
    d["qr"] = d.quarter + "_" + d.rgroup
    bins = {"m4_or_earlier": lambda k: k <= -4, "m3": lambda k: k == -3, "m2": lambda k: k == -2,
            "k0": lambda k: k == 0, "k1": lambda k: k == 1, "k2_plus": lambda k: k >= 2}
    names = []
    for n, fn in bins.items():
        d["ev_" + n] = ((d.grp == "treated") & fn(d.k)).astype(int)
        names.append("ev_" + n)
    specs = {  # שם -> (תוצאה, אפקטים קבועים)
        "main_ytm_FE_quarter_link_durbin": ("ytm_bps", "C(qld)"),
        "alt_spread_over_gov_curve": ("spread", "C(ql)"),
    }
    for sname, (y, fe) in specs.items():
        base = y + " ~ {x} + duration + dur2 + C(bond) + C(qr) + " + fe
        d["ql"] = d.quarter + "_" + d.lk
        R[f"B_did_post__{sname}"] = fmt(smf.ols(base.format(x="post"), d).fit(**cl(d)), ["post"])
        R[f"B_event_study__{sname}__ref_k_minus1"] = fmt(smf.ols(base.format(x=" + ".join(names)), d).fit(**cl(d)), names)
    y, fe = "ytm_bps", "C(qld)"
    base = y + " ~ {x} + duration + dur2 + C(bond) + C(qr) + " + fe
    d2 = d[d.rating_notch != "NR"]
    R["B_robust_rated_only"] = fmt(smf.ols(base.format(x="post"), d2).fit(**cl(d2)), ["post"])
    d3 = d[d.grp.isin(["treated", "never"])]
    R["B_robust_never_treated_controls_only"] = fmt(smf.ols(base.format(x="post"), d3).fit(**cl(d3)), ["post"])
    d5 = d[d.grp.isin(["treated", "not_yet"])]
    R["B_robust_not_yet_treated_controls_only"] = fmt(smf.ols(base.format(x="post"), d5).fit(**cl(d5)), ["post"])
    d4 = c[c.grp.isin(["treated", "never", "not_yet", "always"])].copy()
    d4["post"] = (((d4.grp == "treated") & (d4.k >= 0)) | (d4.grp == "always")).astype(int)
    d4["qr"] = d4.quarter + "_" + d4.rgroup
    R["B_robust_with_always_eligible"] = fmt(smf.ols(base.format(x="post"), d4).fit(**cl(d4)), ["post"])
    pl = d[(d.grp.isin(["never", "not_yet"])) | ((d.grp == "treated") & (d.k < 0))].copy()
    pl["post"] = ((pl.grp == "treated") & (pl.k >= -2)).astype(int)
    R["B_placebo_approval_shifted_2q_earlier"] = fmt(smf.ols(base.format(x="post"), pl).fit(**cl(pl)), ["post"])
    R["B_treated_cohorts_by_approval_quarter"] = (
        c[c.grp == "treated"].drop_duplicates("isin").approval.dt.to_period("Q").astype(str).value_counts().sort_index().to_dict())

    # C. מינון-תגובה (אפקט קבוע למנפיק)
    pb = pd.read_csv(a.panel_dir / "per_bond.csv")
    pb["tot"] = pb.funds_all + pb.tracks_all
    pb["share_any3"] = 100 * pb.bound_any3 / pb.tot
    pb["share_glatt"] = pb.bound_glatt_pct
    pb["share_ada"] = pb.bound_ada_pct
    m = last.merge(pb[["isin", "share_any3", "share_glatt", "share_ada"]], on="isin", how="inner")
    m["share_w20"] = m.share_any3.clip(upper=20)
    m["log_share"] = np.log1p(m.share_any3)
    for y, fe, tag in (("ytm_bps", "C(qld)", "ytm_bps_durbin_FE"), ("spread", "C(lk)", "spread_over_gov_curve")):
        f = y + " ~ {s} + duration + dur2 + lsize + C(rating_notch) + " + fe + " + C(issuer_id)"
        R[f"C_dose_response__{tag}__issuer_FE__share_any3_pp"] = fmt(smf.ols(f.format(s="share_any3"), m).fit(**cl(m)), ["share_any3"])
        R[f"C_dose_response__{tag}__share_winsor20"] = fmt(smf.ols(f.format(s="share_w20"), m).fit(**cl(m)), ["share_w20"])
        R[f"C_dose_response__{tag}__log1p_share"] = fmt(smf.ols(f.format(s="log_share"), m).fit(**cl(m)), ["log_share"])
        R[f"C_dose_response__{tag}__ada_share"] = fmt(smf.ols(f.format(s="share_ada"), m).fit(**cl(m)), ["share_ada"])
        top = m[m.share_any3 < m.share_any3.quantile(0.99)]
        R[f"C_dose_response__{tag}__drop_top1pct"] = fmt(smf.ols(f.format(s="share_any3"), top).fit(**cl(top)), ["share_any3"])
        el = m[m.elig == 1]
        R[f"C_dose_response__{tag}__eligible_only"] = fmt(smf.ols(f.format(s="share_any3"), el).fit(**cl(el)), ["share_any3"])
    # חוסן מרכזי: ללא פיקדונות מובנים / ני"ע מסחריים (נייר שמחירו נמוך מטבעו) - רק אג"ח קונצרני רגיל
    od = m[m.security_type == 'אג"ח קונצרני']
    nb = od[~od.sector.fillna("").str.contains("בנק|ביטוח")]
    for lbl, df in (("ordinary_corporate_only", od), ("ordinary_corporate_excl_banks_insurers", nb)):
        for y, fe in (("ytm_bps", "C(qld)"), ("spread", "C(lk)")):
            f = y + " ~ {s} + duration + dur2 + lsize + C(rating_notch) + " + fe + " + C(issuer_id)"
            R[f"C_dose_response__{y}__{lbl}"] = fmt(smf.ols(f.format(s="share_any3"), df).fit(**cl(df)), ["share_any3"])
            R[f"C_dose_response__{y}__{lbl}_winsor20"] = fmt(smf.ols(f.format(s="share_w20"), df).fit(**cl(df)), ["share_w20"])
        R[f"C_{lbl}_n_bonds_share_over_2pct"] = int((df.share_any3 > 2).sum())
        R[f"C_{lbl}_share_mean_pct"] = round(float(df.share_any3.mean()), 2)
    R["C_share_distribution_pct"] = m.share_any3.describe().round(2).to_dict()
    R["C_bonds_with_share_over_5pct"] = int((m.share_any3 > 5).sum())

    # פילוח הביקוש הכפוף לכשרות לפי סוג נייר: מובנות/מסחרי / בנקים וביטוח / קונצרני רגיל
    raw = pd.read_csv(a.panel_dir / "bond_panel.csv")
    sec = raw.dropna(subset=["sector"]).groupby("isin").sector.agg(lambda v: v.value_counts().index[0]).rename("sector")
    stt = pd.DataFrame(json.load(open(a.revach / "data/securities/site_table.json", encoding="utf-8"))["rows"])
    stt = stt[stt["isin"].astype(bool)].drop_duplicates("isin")[["isin", "security_type"]]
    x = pb.merge(stt, on="isin", how="left").merge(sec, on="isin", how="left")
    struct = x.security_type.isin(['אג"ח מובנות', 'ני"ע מסחריים', 'אג"ח מרובה פדיונות'])
    fin = x.sector.fillna("").str.contains("בנק|ביטוח")
    x["cls"] = np.select([struct, fin, x.sector.isna()], ["מובנות/מסחרי", "קונצרני - בנקים וביטוח", "קונצרני - ענף לא ידוע (לא מוחזק במסלולים)"],
                         "קונצרני - שאר הענפים")
    t = x.groupby("cls").agg(bonds=("isin", "size"), total=("tot", "sum"), bound=("bound_any3", "sum"))
    t["bound_share_pct"] = (100 * t.bound / t.total).round(2)
    t["total_bn"], t["bound_bn"] = (t.total / 1e9).round(1), (t.bound / 1e9).round(1)
    t[["bonds", "total_bn", "bound_bn", "bound_share_pct"]].to_csv(a.panel_dir / "bound_by_instrument_class.csv", encoding="utf-8-sig")
    R["bound_by_instrument_class"] = t[["bonds", "total_bn", "bound_bn", "bound_share_pct"]].to_dict("index")

    out = a.panel_dir / "spread_analysis.json"
    json.dump(R, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1, default=str)
    print(json.dumps(R, ensure_ascii=False, indent=1, default=str))
    c.drop(columns=["bond"]).to_csv(a.panel_dir / "spread_panel.csv", index=False, encoding="utf-8-sig")


if __name__ == "__main__":
    main()
