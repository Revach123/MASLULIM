"""סריקת כל הדוחות בריפו: שמות גליונות ושמות עמודות, לפני ואחרי נרמול.

מריצים אחרי שנוספים דוחות חדשים, כדי לראות אם הופיעו שמות שעוד לא מטופלים
(עמודה "מטופל" = לא בקובצי הסריקה => צריך להוסיף מיפוי ב-pq/מקור_גליונות.pq ובקובץ הזה).

    pip install python-calamine
    python AUTOPILOT/tools/scan_reports.py

פלט: AUTOPILOT/סריקה/גליונות.csv, AUTOPILOT/סריקה/עמודות.csv
הכללים כאן זהים לכללים ב-pq/מקור_גליונות.pq - שינוי באחד מחייב שינוי בשני.
"""
import collections
import csv
import io
import os
import re
import zipfile
from pathlib import Path

from python_calamine import CalamineWorkbook

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "AUTOPILOT" / "סריקה"

TARGET = ["מזומנים ושווי מזומנים","פיקדונות מעל 3 חודשים","איגרות חוב","איגרות חוב ממשלתיות","ניירות ערך מסחריים","מניות מבכ ויהש","קרנות סל","קרנות נאמנות","קרנות השקעה","כתבי אופציה","אופציות","חוזים עתידיים","מוצרים מובנים","הלוואות","אפיק השקעה מובטח תשואה","זכויות מקרקעין","השקעה בחברות מוחזקות","נכסים אחרים","מסגרות אשראי","יתרות התחייבות להשקעה","לא סחיר איגרות חוב ממשלתיות","לא סחיר איגרות חוב מיועדות","לא סחיר ניירות ערך מסחריים","לא סחיר איגרות חוב","לא סחיר מניות מבכ ויהש","לא סחיר כתבי אופציה","לא סחיר אופציות","לא סחיר נגזרים אחרים","לא סחיר מוצרים מובנים"]
SHEET_MAP={'מניות, מב"כ ויה"ש':'מניות מבכ ויהש','לא סחיר מניות, מב"כ ויה"ש':'לא סחיר מניות מבכ ויהש',
 'מניות, מניות בכורה ויחידות השתת':'מניות מבכ ויהש','לא סחיר מניות, מניות בכורה ויחי':'לא סחיר מניות מבכ ויהש',
 'יתרות התחייבויות להשקעה':'יתרות התחייבות להשקעה','יתרת התחייבות להשקעה':'יתרות התחייבות להשקעה','יתרות התחייבות להשקעה (2)':'יתרות התחייבות להשקעה',
 'לא סחיר אגרות חוב ממשלתיות':'לא סחיר איגרות חוב ממשלתיות','לא סחיר אגרות חוב מיועדות':'לא סחיר איגרות חוב מיועדות',
 'פקדונות מעל 3 חודשים':'פיקדונות מעל 3 חודשים'}


def canon_sheet(n: str) -> str:
    n = SHEET_MAP.get(re.sub(r"\s+", " ", n).strip(), re.sub(r"\s+", " ", n).strip())
    if n not in TARGET:
        n = re.sub(r"\d+$", "", n).strip()
    return SHEET_MAP.get(n, n)


JUNK=re.compile(r'^(|עמודה\d*|Column\d+|None|capsule|תא ללא תוכן, המשך בתא הבא)$|^(סוף|תחילת) (צידי|מידע)|הגעת לשדה האחרון')
COLMAP={
 'בעל ענין/צד קשור':'בעל עניין/צד קשור',
 'מספר קופה/קרן/ח.פ.. עבור חברת ביטוח':'מספר קופה/קרן/ח.פ. עבור חברת ביטוח',
 'מספר קופה/קרן/.ח.פ עבור חברת ביטוח':'מספר קופה/קרן/ח.פ. עבור חברת ביטוח',
 'קרן/ח.פ. עבור חברת ביטוח/':'מספר קופה/קרן/ח.פ. עבור חברת ביטוח',
 'מספר מסלול/קרן/קופה':'מספר מסלול',
 'שווי הוגן (באלפי בש"ח)':'שווי הוגן (באלפי ש"ח)','שווי הוגן (אלפי בש"ח)':'שווי הוגן (באלפי ש"ח)',
 'NAV':'NAV (במטבע הדיווח של קרן ההשקעה)','NAV(במטבע הדיווח של קרן ההשקעה)':'NAV (במטבע הדיווח של קרן ההשקעה)',
 'נכס בסיס(כתב אופציה)':'נכס בסיס (כתב אופציה)',
 'מספר מזהה מנפיק':'מספר מנפיק',
 'שווי הנכסים באפיק':'שווי הנכסים באפיק (באלפי ש"ח)',
 'מטבע הפעילות':'מטבע פעילות','שם קרן ההשקעה':'שם קרן השקעה',
 'תאריך העמדת מחויבות לקרן השקעה':'תאריך העמדת התחייבות לקרן השקעה',
 'שם נכס':'שם הנכס האחר',
 'פטקור מוביל':'פקטור מוביל','פטקור נוסף':'פקטור נוסף','Reset תדירות':'תדירות Reset',
 'Counterparty - צד נגדי':'צד נגדי - Counterparty','CSA - נספח התחשבנות בטחונות':'נספח התחשבנות בטחונות - CSA',
 'שיעור מנכסי ההשקעה (רגל 2)':'שיעור מנכסי אפיק ההשקעה (רגל 2)',
 'שיעור מסך אפיק ההשקעה (רגל 2)':'שיעור מסך נכסי ההשקעה (רגל 2)',
 'שער חליפין2':'שער חליפין (רגל 2)',
}
def ncol(h):
    h=re.sub(r'\s+',' ',re.sub('[\u200e\u200f\u202a-\u202e\u2066-\u2069]','',str(h)).replace('\xa0',' ')).strip()
    # כותרת "הפוכה" (RTL): "(1 מספר עסקה (רגל" -> "מספר עסקה (רגל 1)"
    if h.startswith('(') and h.count('(')>h.count(')'):
        m=re.match(r'^\((\d*)\s*',h); lead=m.group(1); h=h[m.end():]
        h=h+(' '+lead if lead else '')+')'
    h=re.sub(r'^(\d+) (.+) \(רגל\)$', r'\2 (רגל \1)', h)
    h=h.replace('(בש"ח)','(באלפי ש"ח)').replace('(נטו בש"ח)','(נטו באלפי ש"ח)')
    return COLMAP.get(h,h)
def headers(raw):
    """raw header list -> list of (index,name) kept, after cut/dedupe"""
    names=[ncol(x) for x in raw]
    last=next((i for i,n in enumerate(names) if n=='שיעור מסך נכסי ההשקעה'),len(names)-1)
    out=[];seen={}
    hasTrack='מספר מסלול' in names
    for i,n in enumerate(names[:last+1]):
        if JUNK.search(n): continue
        if n in seen:
            seen[n]+=1
            if n=='שער חליפין': n='שער חליפין (רגל 2)'
            else: n=f'{n} ({seen[n]})'
        else: seen[n]=1
        out.append((i,n))
    # שער חליפין כפול בנגזרים: הראשון הוא רגל 1
    if any(n=='שער חליפין (רגל 2)' for _,n in out):
        out=[(i,'שער חליפין (רגל 1)' if n=='שער חליפין' else n) for i,n in out]
    return out


def scan_file(label, wb, out):
    for sn in wb.sheet_names:
        # כמו ב-pq/מקור_גליונות.pq: חיפוש שורת הכותרות ב-50 שורות / 20 עמודות, וגיבוי לפי
        # "שיעור מסך נכסי ההשקעה" כששתי כותרות העמודות הראשונות ריקות
        d = wb.get_sheet_by_name(sn).to_python(nrows=50)
        hi = next((i for i, r in enumerate(d) if any(isinstance(x, str) and "מספר מסלול" in x for x in r[:20])), None)
        hdr = [str(x) for x in d[hi]] if hi is not None else None
        if hdr is None:
            hp = next((i for i, r in enumerate(d) if "שיעור מסך נכסי ההשקעה" in [ncol(x) for x in r]), None)
            if hp is not None:
                hdr = [str(x) for x in d[hp]]
                lead = next((i for i, x in enumerate(hdr) if ncol(x) != ""), len(hdr))
                if lead >= 2:
                    hdr[lead - 2], hdr[lead - 1] = "מספר קופה/קרן/ח.פ. עבור חברת ביטוח", "מספר מסלול"
        out.append((label, sn, hdr))


def main():
    rows = []
    files = sorted(Path(dp) / f for dp, _, fs in os.walk(REPO / "reports") for f in fs)
    for p in files:
        rel = p.relative_to(REPO).as_posix()
        if p.suffix.lower() == ".zip":
            z = zipfile.ZipFile(p)
            for n in z.namelist():
                if n.lower().endswith(".xlsx"):
                    scan_file(f"{rel}!{n}", CalamineWorkbook.from_filelike(io.BytesIO(z.read(n))), rows)
        elif p.suffix.lower() == ".xlsx":
            scan_file(rel, CalamineWorkbook.from_path(p), rows)

    OUT.mkdir(exist_ok=True)
    sheets = collections.defaultdict(lambda: [0, ""])
    cols = collections.defaultdict(lambda: [0, ""])
    for f, sn, hdr in rows:
        c = canon_sheet(sn)
        s = sheets[(sn, c)]
        s[0] += 1
        s[1] = s[1] or f
        if hdr is None or c not in TARGET:
            continue
        kept = dict(headers(hdr))
        # עמודות שאחרי עמודה 100 הן שאריות ריקות בקבצים בודדים (יש קובץ עם 16,000 כותרות)
        for i, raw in enumerate(hdr[:100]):
            norm = kept.get(i, "")
            k = cols[(c, raw, norm)]
            k[0] += 1
            k[1] = k[1] or f
    with open(OUT / "גליונות.csv", "w", encoding="utf-8-sig", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["שם גליון בקובץ", "שם מנורמל", "נכלל בפלט", "מספר קבצים", "דוגמה"])
        for (raw, c), (n, ex) in sorted(sheets.items(), key=lambda kv: (kv[0][1], -kv[1][0])):
            w.writerow([raw, c, "כן" if c in TARGET else "לא", n, ex])
    with open(OUT / "עמודות.csv", "w", encoding="utf-8-sig", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["גליון", "שם עמודה בקובץ", "שם מנורמל (ריק = הושמטה)", "שונה בנרמול", "מספר קבצים", "דוגמה"])
        for (c, raw, norm), (n, ex) in sorted(cols.items(), key=lambda kv: (kv[0][0], kv[0][2], -kv[1][0])):
            if raw.strip() == "" and norm == "":
                continue
            w.writerow([c, raw, norm, "כן" if raw != norm else "", n, ex])
    print(f"{len(files)} קבצים, {len(rows)} גליונות -> {OUT}")


if __name__ == "__main__":
    main()
