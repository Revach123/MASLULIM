"""בונה את Autopilot_v3.xlsx מתוך קובץ העבודה הקיים + שאילתות ה-Power Query שב-AUTOPILOT/pq.

מה הסקריפט עושה (הקובץ המקורי לא משתנה):
  1. מחליף בקובץ את FileList ואת מקור_גליונות בגרסאות החדשות.
  2. מוסיף את השאילתות החדשות (הגדרות, מניפסט, FileList_GitHub, FileList_מקומי, fnבחירת_דוחות,
     כשרות_מסלולים, רשימת הרב לוין, fnבנה_גליון) ושאילתה לכל גליון פלט (Connection only).
  3. מוסיף גליון "כשרות מסלולים" עם הטבלה טבלת_כשרות_מסלולים (מסלולים ששמם כולל הלכה/כשר,
     מתוך גליון Masterlist), למילוי ידני.

שימוש:
    python AUTOPILOT/tools/build_workbook.py [--check-only]
--check-only: רק כותב את Section1.m ל-AUTOPILOT/pq/_Section1.m (לבדיקת תחביר), בלי לבנות xlsx.
"""
import base64
import io
import re
import struct
import sys
import urllib.parse
import uuid
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "Autopilot חדש חדש_v2.xlsx"
OUT = ROOT / "Autopilot_v3.xlsx"
PQ = ROOT / "pq"

# שאילתה -> קובץ pq. הסדר = הסדר בקובץ.
QUERIES = [
    ("הגדרות", "הגדרות.pq", "sRecord"),
    ("מניפסט", "מניפסט.pq", "sTable"),
    ("fnבחירת_דוחות", "fnבחירת_דוחות.pq", "sFunction"),
    ("FileList_GitHub", "FileList_GitHub.pq", "sTable"),
    ("FileList_מקומי", "FileList_מקומי.pq", "sTable"),
    ("FileList", "FileList.pq", "sTable"),
    ("מקור_גליונות", "מקור_גליונות.pq", "sTable"),
    ("כשרות_מסלולים", "כשרות_מסלולים.pq", "sTable"),
    ("רשימת הרב לוין", "רשימת_הרב_לוין.pq", "sTable"),
    ("fnבנה_גליון", "fnבנה_גליון.pq", "sFunction"),
]

# גליונות פלט: שם השאילתה (= שם הגליון) -> (קטגוריות מקור, סוג)
OUTPUT_SHEETS = [
    ("מזומנים ושווי מזומנים", ["מזומנים ושווי מזומנים"], None),
    ("פיקדונות מעל 3 חודשים", ["פיקדונות מעל 3 חודשים"], None),
    ('אג"ח קונצרני - פירוט', ["איגרות חוב", "ניירות ערך מסחריים", "לא סחיר איגרות חוב", "לא סחיר ניירות ערך מסחריים"], "אגח קונצרני"),
    ('אג"ח ממשלתי - פירוט', ["איגרות חוב ממשלתיות", "לא סחיר איגרות חוב ממשלתיות", "לא סחיר איגרות חוב מיועדות"], "אגח ממשלתי"),
    ("מניות מבכ ויהש", ["מניות מבכ ויהש"], None),
    ("לא סחיר מניות מבכ ויהש", ["לא סחיר מניות מבכ ויהש"], None),
    ("קרנות סל", ["קרנות סל"], "קרנות"),
    ("קרנות נאמנות", ["קרנות נאמנות"], "קרנות"),
    ("קרנות השקעה", ["קרנות השקעה"], None),
    ("כתבי אופציה", ["כתבי אופציה"], None),
    ("לא סחיר כתבי אופציה", ["לא סחיר כתבי אופציה"], None),
    ("אופציות", ["אופציות"], None),
    ("לא סחיר אופציות", ["לא סחיר אופציות"], None),
    ("חוזים עתידיים", ["חוזים עתידיים"], None),
    ("לא סחיר נגזרים אחרים", ["לא סחיר נגזרים אחרים"], None),
    ("מוצרים מובנים", ["מוצרים מובנים"], None),
    ("לא סחיר מוצרים מובנים", ["לא סחיר מוצרים מובנים"], None),
    ("הלוואות", ["הלוואות"], None),
    ("אפיק השקעה מובטח תשואה", ["אפיק השקעה מובטח תשואה"], None),
    ("זכויות מקרקעין", ["זכויות מקרקעין"], None),
    ("השקעה בחברות מוחזקות", ["השקעה בחברות מוחזקות"], None),
    ("נכסים אחרים", ["נכסים אחרים"], None),
    ("מסגרות אשראי", ["מסגרות אשראי"], None),
    ("יתרות התחייבות להשקעה", ["יתרות התחייבות להשקעה"], None),
]

KASHRUT_SHEET = "כשרות מסלולים"
KASHRUT_TABLE = "טבלת_כשרות_מסלולים"
KASHRUT_COLS = ["גלאט הון", "עדה חרדית", "תשואה כהלכה", "הרב דביר"]


def m_str(s: str) -> str:
    return '"' + s.replace('"', '""') + '"'


def m_name(s: str) -> str:
    return "#" + m_str(s)


def strip_comments_header(text: str) -> str:
    return text.strip().lstrip("﻿")


def build_section(old_section: str) -> tuple[str, list[tuple[str, str]]]:
    """מחזיר (Section1.m חדש, רשימת (שם, ResultType) של שאילתות חדשות)."""
    # פירוק ל-shared blocks
    starts = [m.start() for m in re.finditer(r"^shared ", old_section, re.M)]
    head = old_section[: starts[0]]
    blocks = [old_section[a:b] for a, b in zip(starts, starts[1:] + [len(old_section)])]

    def block_name(b: str) -> str:
        m = re.match(r'shared (#"(?:[^"]|"")*"|[^\s=]+)\s*=', b)
        n = m.group(1)
        return n[2:-1].replace('""', '"') if n.startswith('#"') else n

    existing = {block_name(b): b for b in blocks}
    new_defs = []
    for name, fname, rtype in QUERIES:
        body = strip_comments_header((PQ / fname).read_text(encoding="utf-8"))
        new_defs.append((name, body, rtype))
    for name, cats, kind in OUTPUT_SHEETS:
        body = "fnבנה_גליון({" + ", ".join(m_str(c) for c in cats) + "}, " + (m_str(kind) if kind else "null") + ")"
        new_defs.append((name, body, "sTable"))

    replaced = set()
    out_blocks = []
    for b in blocks:
        n = block_name(b)
        hit = next((d for d in new_defs if d[0] == n), None)
        if hit:
            out_blocks.append(f"shared {m_name(n)} = {hit[1]};\n\n")
            replaced.add(n)
        else:
            out_blocks.append(b)
    added = []
    for name, body, rtype in new_defs:
        if name in replaced:
            continue
        if name in existing:
            raise SystemExit(f"שם כפול: {name}")
        out_blocks.append(f"shared {m_name(name)} = {body};\n\n")
        added.append((name, rtype))
    return head + "".join(out_blocks), added


def meta_item(name: str, rtype: str) -> str:
    path = "Section1/" + urllib.parse.quote(name, safe="_")
    entries = [
        ("IsPrivate", "l0"), ("QueryID", "s" + str(uuid.uuid4())), ("FillEnabled", "l0"),
        ("FillObjectType", "sConnectionOnly"), ("FillToDataModelEnabled", "l0"),
        ("NavigationStepName", "sNavigation"), ("NameUpdatedAfterFill", "l0"),
        ("ResultType", rtype), ("BufferNextRefresh", "l1"), ("FilledCompleteResultToWorksheet", "l0"),
        ("AddedToDataModel", "l0"), ("FillErrorCode", "sUnknown"), ("FillStatus", "sComplete"),
    ]
    e = "".join(f'<Entry Type="{t}" Value="{escape(v)}" />' for t, v in entries)
    return (f"<Item><ItemLocation><ItemType>Formula</ItemType><ItemPath>{path}</ItemPath></ItemLocation>"
            f"<StableEntries>{e}</StableEntries></Item>"
            f"<Item><ItemLocation><ItemType>Formula</ItemType><ItemPath>{path}/Source</ItemPath></ItemLocation>"
            f"<StableEntries /></Item>")


def patch_mashup(item_xml: bytes) -> tuple[bytes, str]:
    text = item_xml.decode("utf-16")
    m = re.search(r">([A-Za-z0-9+/=\s]+)</DataMashup>", text)
    blob = base64.b64decode(m.group(1))
    o = 0
    version, = struct.unpack_from("<I", blob, o); o += 4
    n, = struct.unpack_from("<I", blob, o); o += 4
    pkg = blob[o:o + n]; o += n
    n, = struct.unpack_from("<I", blob, o); o += 4
    perm = blob[o:o + n]; o += n
    n, = struct.unpack_from("<I", blob, o); o += 4
    meta = blob[o:o + n]; o += n
    n, = struct.unpack_from("<I", blob, o); o += 4
    bind = blob[o:o + n]; o += n
    assert o == len(blob)

    zin = zipfile.ZipFile(io.BytesIO(pkg))
    old_section = zin.read("Formulas/Section1.m").decode("utf-8-sig")
    section, added = build_section(old_section)
    zbuf = io.BytesIO()
    with zipfile.ZipFile(zbuf, "w", zipfile.ZIP_DEFLATED) as zout:
        for info in zin.infolist():
            data = section.encode("utf-8") if info.filename == "Formulas/Section1.m" else zin.read(info.filename)
            zout.writestr(info.filename, data)
    new_pkg = zbuf.getvalue()

    mver, mlen = struct.unpack_from("<II", meta, 0)
    mxml = meta[8:8 + mlen].decode("utf-8-sig")
    mrest = meta[8 + mlen:]
    items = "".join(meta_item(nm, rt) for nm, rt in added)
    mxml = mxml.replace("</Items>", items + "</Items>", 1)
    mxml_b = b"\xef\xbb\xbf" + mxml.encode("utf-8")
    new_meta = struct.pack("<II", mver, len(mxml_b)) + mxml_b + mrest

    out = (struct.pack("<I", version) + struct.pack("<I", len(new_pkg)) + new_pkg
           + struct.pack("<I", len(perm)) + perm + struct.pack("<I", len(new_meta)) + new_meta
           + struct.pack("<I", len(bind)) + bind)
    b64 = base64.b64encode(out).decode("ascii")
    new_text = text[:m.start(1)] + b64 + text[m.end(1):]
    return b"\xff\xfe" + new_text.encode("utf-16-le"), section


def col_letter(i: int) -> str:
    s = ""
    i += 1
    while i:
        i, r = divmod(i - 1, 26)
        s = chr(65 + r) + s
    return s


def kashrut_rows(src_zip: zipfile.ZipFile) -> list[list[str]]:
    from python_calamine import CalamineWorkbook
    wb = CalamineWorkbook.from_filelike(io.BytesIO(SRC.read_bytes()))
    d = wb.get_sheet_by_name("Masterlist").to_python()
    h = d[0]
    ix = {c: h.index(c) for c in ("מפתח", "חברה", "שם מסלול", "סוג מסלול")}
    rows = []
    for r in d[1:]:
        name = str(r[ix["שם מסלול"]] or "")
        if "הלכה" in name or "כשר" in name:
            rows.append([str(r[ix[c]] or "") for c in ("מפתח", "חברה", "שם מסלול", "סוג מסלול")] + [""] * len(KASHRUT_COLS))
    rows.sort(key=lambda r: (r[1], r[2]))
    return rows


def sheet_xml(header: list[str], rows: list[list[str]]) -> str:
    def cell(ref, v):
        if v == "":
            return ""
        return f'<c r="{ref}" t="inlineStr"><is><t>{escape(v)}</t></is></c>'
    out = []
    for ri, r in enumerate([header] + rows, start=1):
        cells = "".join(cell(f"{col_letter(ci)}{ri}", v) for ci, v in enumerate(r))
        out.append(f'<row r="{ri}">{cells}</row>')
    last = f"{col_letter(len(header) - 1)}{len(rows) + 1}"
    return ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            f'<dimension ref="A1:{last}"/><sheetViews><sheetView rightToLeft="1" workbookViewId="0"/></sheetViews>'
            '<sheetFormatPr defaultRowHeight="15"/>'
            '<cols><col min="1" max="1" width="18" customWidth="1"/><col min="2" max="2" width="14" customWidth="1"/>'
            '<col min="3" max="3" width="40" customWidth="1"/><col min="4" max="8" width="14" customWidth="1"/></cols>'
            f'<sheetData>{"".join(out)}</sheetData>'
            '<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/>'
            '<tableParts count="1"><tablePart r:id="rId1"/></tableParts></worksheet>'), last


def table_xml(tid: int, header: list[str], ref: str) -> str:
    cols = "".join(f'<tableColumn id="{i + 1}" name="{escape(h)}"/>' for i, h in enumerate(header))
    return ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            f'<table xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" id="{tid}" '
            f'name="{KASHRUT_TABLE}" displayName="{KASHRUT_TABLE}" ref="{ref}" totalsRowShown="0">'
            f'<autoFilter ref="{ref}"/><tableColumns count="{len(header)}">{cols}</tableColumns>'
            '<tableStyleInfo name="TableStyleMedium2" showFirstColumn="0" showLastColumn="0" '
            'showRowStripes="1" showColumnStripes="0"/></table>')


def main():
    check_only = "--check-only" in sys.argv
    zin = zipfile.ZipFile(SRC)
    new_item, section = patch_mashup(zin.read("customXml/item1.xml"))
    (PQ / "_Section1.m").write_text(section, encoding="utf-8")
    if check_only:
        print("נכתב", PQ / "_Section1.m")
        return

    names = zin.namelist()
    sheet_nums = [int(m.group(1)) for n in names if (m := re.match(r"xl/worksheets/sheet(\d+)\.xml$", n))]
    table_nums = [int(m.group(1)) for n in names if (m := re.match(r"xl/tables/table(\d+)\.xml$", n))]
    sn, tn = max(sheet_nums) + 1, max(table_nums) + 1
    table_ids = [int(re.search(rb'<table [^>]*\bid="(\d+)"', zin.read(f"xl/tables/table{i}.xml")).group(1)) for i in table_nums]
    tid = max(table_ids) + 1

    header = ["מפתח", "חברה", "שם מסלול", "סוג מסלול"] + KASHRUT_COLS
    rows = kashrut_rows(zin)
    sxml, last = sheet_xml(header, rows)
    txml = table_xml(tid, header, f"A1:{last}")

    wb = zin.read("xl/workbook.xml").decode("utf-8")
    if f'name="{KASHRUT_SHEET}"' in wb:
        raise SystemExit("הגליון כבר קיים")
    rels = zin.read("xl/_rels/workbook.xml.rels").decode("utf-8")
    rid_nums = [int(x) for x in re.findall(r'Id="rId(\d+)"', rels)]
    rid = f"rId{max(rid_nums) + 1}"
    sheet_id = max(int(x) for x in re.findall(r'<sheet [^>]*sheetId="(\d+)"', wb)) + 1
    wb = wb.replace("</sheets>", f'<sheet name="{KASHRUT_SHEET}" sheetId="{sheet_id}" r:id="{rid}"/></sheets>', 1)
    rels = rels.replace("</Relationships>",
                        f'<Relationship Id="{rid}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
                        f'Target="worksheets/sheet{sn}.xml"/></Relationships>', 1)
    ct = zin.read("[Content_Types].xml").decode("utf-8")
    ct = ct.replace("</Types>",
                    f'<Override PartName="/xl/worksheets/sheet{sn}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
                    f'<Override PartName="/xl/tables/table{tn}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml"/></Types>', 1)
    srels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
             '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
             f'<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/table" Target="../tables/table{tn}.xml"/>'
             '</Relationships>')

    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as zout:
        for info in zin.infolist():
            n = info.filename
            if n == "customXml/item1.xml":
                data = new_item
            elif n == "xl/workbook.xml":
                data = wb.encode("utf-8")
            elif n == "xl/_rels/workbook.xml.rels":
                data = rels.encode("utf-8")
            elif n == "[Content_Types].xml":
                data = ct.encode("utf-8")
            else:
                data = zin.read(n)
            zout.writestr(info, data)
        zout.writestr(f"xl/worksheets/sheet{sn}.xml", sxml.encode("utf-8"))
        zout.writestr(f"xl/worksheets/_rels/sheet{sn}.xml.rels", srels.encode("utf-8"))
        zout.writestr(f"xl/tables/table{tn}.xml", txml.encode("utf-8"))
    print("נכתב", OUT, f"({len(rows)} מסלולים בטבלת הכשרות)")


if __name__ == "__main__":
    main()
