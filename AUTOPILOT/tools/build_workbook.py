"""בונה את Autopilot_v3.xlsx מתוך קובץ העבודה הקיים + שאילתות ה-Power Query שב-AUTOPILOT/pq.

מה הסקריפט עושה (הקובץ המקורי לא משתנה):
  1. משאיר מהקובץ המקורי רק את מה שגליונות הפלט צריכים: FileList, Masterlist ושאילתות המקור שלו, נתוני קרנות,
     אגח - היתר עסקה, וגליון Masterlist. כל שאר השאילתות, הגליונות והחיבורים נמחקים.
  2. מוסיף את השאילתות החדשות (הגדרות, עדה - גיליון, כשרות מסלולים, קרנות בפיקוח הרב דביר, רשימת הרב לוין, fnבנה_גליון) ושאילתה לכל גליון פלט, טעונה לטבלה בגליון משלה.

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
    ("fnמקור_גליונות", "fnמקור_גליונות.pq", "sFunction"),
    ("fnחיתוך_ריקים", "fnחיתוך_ריקים.pq", "sFunction"),
    ("עדה - גיליון", "עדה_גיליון.pq", "sTable"),
    ("גליון כשרות", "גליון_כשרות.pq", "sTable"),
    ("fnעמודת_כשרות", "fnעמודת_כשרות.pq", "sFunction"),
    ("כשרות מסלולים", "כשרות_מסלולים.pq", "sTable"),
    ("קרנות בפיקוח הרב דביר", "קרנות_בפיקוח_הרב_דביר.pq", "sTable"),
    ("רשימת הרב לוין", "רשימת_הרב_לוין.pq", "sTable"),
    ("fnבנה_גליון", "fnבנה_גליון.pq", "sFunction"),
]

# גליונות פלט: שם השאילתה (= שם הגליון) -> (קטגוריות מקור, סוג)
OUTPUT_SHEETS = [
    ("מזומנים ושווי מזומנים", ["מזומנים ושווי מזומנים"], None),
    ("פיקדונות מעל 3 חודשים", ["פיקדונות מעל 3 חודשים"], None),
    ("אגח קונצרני - פירוט", ["איגרות חוב", "ניירות ערך מסחריים", "לא סחיר איגרות חוב", "לא סחיר ניירות ערך מסחריים"], "אגח קונצרני"),
    ("אגח ממשלתי - פירוט", ["איגרות חוב ממשלתיות", "לא סחיר איגרות חוב ממשלתיות", "לא סחיר איגרות חוב מיועדות"], "אגח ממשלתי"),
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



def m_str(s: str) -> str:
    return '"' + s.replace('"', '""') + '"'


def m_name(s: str) -> str:
    return "#" + m_str(s)


def strip_comments_header(text: str) -> str:
    return text.strip().lstrip("﻿")


# שאילתות מקוריות שנשארות טעונות לגליון שלהן (הגליונות החדשים קוראים את הטבלה מהגליון)
KEEP_LOADED = ["Masterlist"]


def block_name(b: str) -> str:
    m = re.match(r'shared (#"(?:[^"]|"")*"|[^\s=]+)\s*=', b)
    n = m.group(1)
    return n[2:-1].replace('""', '"') if n.startswith('#"') else n
KEPT_QUERIES: set = set()


def block_refs(block: str, names) -> set:
    """שמות שאילתות שהבלוק מפנה אליהן (בלי הערות ומחרוזות)."""
    body = re.sub(r"//[^\n]*", "", block.split("=", 1)[1])
    quoted = {x.replace('""', '"') for x in re.findall(r'#"((?:[^"]|"")*)"', body)}
    bare = re.sub(r'"(?:[^"]|"")*"', "", re.sub(r'#"(?:[^"]|"")*"', "", body))
    ids = set(re.findall(r"[\w.]+", bare))
    return {n for n in names if n in quoted or n in ids}


def closure(blocks: dict, roots) -> set:
    need, stack = set(), list(roots)
    while stack:
        n = stack.pop()
        if n in need or n not in blocks:
            continue
        need.add(n)
        stack += list(block_refs(blocks[n], blocks) - need)
    return need


# תיקונים בשאילתות המקור (שאר הקוד שלהן נשמר כמו שהוא).
# חיפוש שם חברה ב-שמות_חברה: "{0}?[Column2]" נכשל ב-"cannot apply field access to the type Null"
# כשאין התאמה (שם חברה חדש במאגר) או כשהשם ריק - והשגיאה מפילה את Masterlist כולה.
# הגרסה הבטוחה מחזירה את השם המקורי בכל מקרה כזה.
UNSAFE_NAME_LOOKUP = "Table.SelectRows(שמות_חברה, each Text.Contains(currentValue, [Column1])){0}?[Column2] ?? currentValue"
SAFE_NAME_LOOKUP = ("List.First(Table.SelectRows(שמות_חברה, each currentValue <> null and [Column1] <> null and [Column1] <> \"\" "
                    "and Text.Contains(Text.From(currentValue), Text.From([Column1])))[Column2], null) ?? currentValue")
ORIGINAL_PATCHES = [(UNSAFE_NAME_LOOKUP, SAFE_NAME_LOOKUP)]


def patch_original(block: str) -> str:
    for old, new in ORIGINAL_PATCHES:
        block = block.replace(old, new)
    # הגנה מלאה: אף צורה של גישה לשדה על תוצאה אופציונלית ("}?[" ) לא נשארת בלי טיפול
    if re.search(r"\}\?\[", block):
        raise SystemExit(f"גישה לא בטוחה לשדה ב-{block_name(block)}")
    return block


def build_section(old_section: str) -> tuple[str, list[tuple[str, str]]]:
    """מחזיר (Section1.m חדש, רשימת (שם, ResultType) של שאילתות חדשות)."""
    # פירוק ל-shared blocks
    starts = [m.start() for m in re.finditer(r"^shared ", old_section, re.M)]
    head = old_section[: starts[0]]
    blocks = [old_section[a:b] for a, b in zip(starts, starts[1:] + [len(old_section)])]

    existing = {block_name(b): b for b in blocks}
    new_defs = []
    for name, fname, rtype in QUERIES:
        body = strip_comments_header((PQ / fname).read_text(encoding="utf-8"))
        new_defs.append((name, body, rtype))
    for name, cats, kind in OUTPUT_SHEETS:
        body = "fnבנה_גליון({" + ", ".join(m_str(c) for c in cats) + "}, " + (m_str(kind) if kind else "null") + ")"
        new_defs.append((name, body, "sTable"))

    blocks = [patch_original(b) for b in blocks]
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
    # רק מה שגליונות הפלט צריכים (+ Masterlist, שהטבלה שלו נקראת מהגליון) - כל השאר נמחק
    named = {block_name(b): b for b in out_blocks}
    keep = closure(named, [n for n, _, _ in OUTPUT_SHEETS] + KEEP_LOADED)
    KEPT_QUERIES.clear(); KEPT_QUERIES.update(keep)
    return head + "".join(b for b in out_blocks if block_name(b) in keep), added


OUTPUT_NAMES = {n for n, _, _ in OUTPUT_SHEETS}


def table_name(query: str) -> str:
    """שם טבלה חוקי באקסל: אותיות/ספרות/קו תחתון."""
    return re.sub(r"_+", "_", re.sub(r"[^\w]", "_", query)).strip("_")


def meta_item(name: str, rtype: str) -> str:
    path = "Section1/" + urllib.parse.quote(name, safe="_")
    if name in OUTPUT_NAMES:
        fill = [("FillEnabled", "l1"), ("FillObjectType", "sTable"), ("FillTarget", "s" + table_name(name))]
    else:
        fill = [("FillEnabled", "l0"), ("FillObjectType", "sConnectionOnly")]
    entries = [
        ("IsPrivate", "l0"), ("QueryID", "s" + str(uuid.uuid4()))] + fill + [("FillToDataModelEnabled", "l0"),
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
    # פריטי metadata של שאילתות שנמחקו
    def keep_item(m):
        path = urllib.parse.unquote(m.group(1))
        if not path.startswith("Section1/"):
            return m.group(0)
        q = path[len("Section1/"):]
        return m.group(0) if any(q == k or q.startswith(k + "/") for k in KEPT_QUERIES) else ""
    mxml = re.sub(r"<Item><ItemLocation><ItemType>Formula</ItemType><ItemPath>([^<]*)</ItemPath></ItemLocation>.*?</Item>",
                  keep_item, mxml, flags=re.S)
    mxml_b = b"\xef\xbb\xbf" + mxml.encode("utf-8")
    new_meta = struct.pack("<II", mver, len(mxml_b)) + mxml_b + mrest

    out = (struct.pack("<I", version) + struct.pack("<I", len(new_pkg)) + new_pkg
           + struct.pack("<I", len(perm)) + perm + struct.pack("<I", len(new_meta)) + new_meta
           + struct.pack("<I", len(bind)) + bind)
    b64 = base64.b64encode(out).decode("ascii")
    new_text = text[:m.start(1)] + b64 + text[m.end(1):]
    return b"\xff\xfe" + new_text.encode("utf-16-le"), section


XQ = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
PLACEHOLDER = "מפתח"  # עמודה שקיימת בכל גליונות הפלט; ברענון הראשון אקסל מעדכן את הטבלה לכל העמודות


KEEP_SHEETS = ["Masterlist"]


def prune_workbook(parts: dict) -> None:
    """משאיר בקובץ רק את הגליונות שב-KEEP_SHEETS (וטבלאותיהם), ואת החיבורים של השאילתות שנשארו."""
    wb = parts["xl/workbook.xml"].decode("utf-8")
    rels = parts["xl/_rels/workbook.xml.rels"].decode("utf-8")
    ct = parts["[Content_Types].xml"].decode("utf-8")
    rel_target = {}
    for m in re.finditer(r"<Relationship [^>]*/>", rels):
        a = dict(re.findall(r'(\w+)="([^"]*)"', m.group(0)))
        rel_target[a["Id"]] = a
    sheets = re.findall(r'<sheet [^>]*/>', wb)
    removed_parts, kept_index, removed_rids, new_index = [], {}, [], 0
    for i, s in enumerate(sheets):
        name = re.search(r'name="([^"]+)"', s).group(1)
        rid = re.search(r'r:id="([^"]+)"', s).group(1)
        if name in KEEP_SHEETS:
            kept_index[i] = new_index; new_index += 1
            continue
        wb = wb.replace(s, "")
        removed_rids.append(rid)
        sheet_part = "xl/" + rel_target[rid]["Target"].lstrip("/").replace("xl/", "", 1)
        removed_parts.append(sheet_part)
        srels = sheet_part.replace("worksheets/", "worksheets/_rels/") + ".rels"
        if srels in parts:
            removed_parts.append(srels)
            # queryTable שמקושר לגליון ישירות (בלי טבלה)
            for q in re.findall(r'Target="\.\./queryTables/([^"]+)"', parts[srels].decode("utf-8")):
                removed_parts.append("xl/queryTables/" + q)
            for tgt in re.findall(r'Target="\.\./tables/([^"]+)"', parts[srels].decode("utf-8")):
                tp = "xl/tables/" + tgt
                removed_parts.append(tp)
                trels = "xl/tables/_rels/" + tgt + ".rels"
                if trels in parts:
                    removed_parts.append(trels)
                    for q in re.findall(r'Target="\.\./queryTables/([^"]+)"', parts[trels].decode("utf-8")):
                        removed_parts.append("xl/queryTables/" + q)
    # calcChain מתייחס לתאים בגליונות שנמחקו - אקסל בונה אותו מחדש
    for rid, a in rel_target.items():
        if a["Target"].endswith("calcChain.xml"):
            removed_rids.append(rid); removed_parts.append("xl/calcChain.xml")

    def fix_defined(m):
        d = m.group(0)
        ls = re.search(r'localSheetId="(\d+)"', d)
        if ls:
            i = int(ls.group(1))
            return "" if i not in kept_index else d.replace(ls.group(0), f'localSheetId="{kept_index[i]}"')
        return d if any(k in d for k in KEEP_SHEETS) or "!" not in d else ""
    wb = re.sub(r"<definedName [^>]*>.*?</definedName>", fix_defined, wb)
    wb = re.sub(r"<definedNames></definedNames>", "", wb)
    wb = re.sub(r'(firstSheet|activeTab)="\d+"', r'\1="0"', wb)
    parts["xl/workbook.xml"] = wb.encode("utf-8")
    for rid in removed_rids:
        rels = re.sub(rf'<Relationship [^>]*Id="{rid}"[^>]*/>', "", rels)
    parts["xl/_rels/workbook.xml.rels"] = rels.encode("utf-8")
    for pp in removed_parts:
        parts.pop(pp, None)
        ct = re.sub(rf'<Override PartName="/{re.escape(pp)}"[^>]*/>', "", ct)
    parts["[Content_Types].xml"] = ct.encode("utf-8")

    # חיבורים: רק של שאילתות שנשארו
    conns = parts["xl/connections.xml"].decode("utf-8")
    def keep_conn(m):
        loc = re.search(r"Location=(?:&quot;(.*?)&quot;|([^;]*));", m.group(0))
        q = (loc.group(1) or loc.group(2)) if loc else None
        q = q.replace("&quot;&quot;", '"') if q else q
        return m.group(0) if q in KEPT_QUERIES else ""
    parts["xl/connections.xml"] = re.sub(r"<connection [^>]*>.*?</connection>", keep_conn, conns, flags=re.S).encode("utf-8")


def write_app_xml(parts: dict) -> None:
    names = re.findall(r'<sheet name="([^"]+)"', parts["xl/workbook.xml"].decode("utf-8"))
    lst = "".join(f"<vt:lpstr>{n}</vt:lpstr>" for n in names)
    parts["docProps/app.xml"] = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" '
        'xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">'
        '<Application>Microsoft Excel</Application><DocSecurity>0</DocSecurity><ScaleCrop>false</ScaleCrop>'
        f'<HeadingPairs><vt:vector size="2" baseType="variant"><vt:variant><vt:lpstr>Worksheets</vt:lpstr></vt:variant>'
        f'<vt:variant><vt:i4>{len(names)}</vt:i4></vt:variant></vt:vector></HeadingPairs>'
        f'<TitlesOfParts><vt:vector size="{len(names)}" baseType="lpstr">{lst}</vt:vector></TitlesOfParts>'
        '<LinksUpToDate>false</LinksUpToDate><SharedDoc>false</SharedDoc><HyperlinksChanged>false</HyperlinksChanged>'
        '<AppVersion>16.0300</AppVersion></Properties>').encode("utf-8")


def add_loaded_tables(parts: dict) -> None:
    """מוסיף לכל שאילתת גליון פלט גליון + טבלה מקושרת (queryTable) + חיבור, כמו Load To > Table."""
    wb = parts["xl/workbook.xml"].decode("utf-8")
    rels = parts["xl/_rels/workbook.xml.rels"].decode("utf-8")
    conns = parts["xl/connections.xml"].decode("utf-8")
    ct = parts["[Content_Types].xml"].decode("utf-8")

    def nums(pattern, text):
        return [int(x) for x in re.findall(pattern, text)]

    tables_text = "".join(v.decode("utf-8") for k, v in parts.items() if k.startswith("xl/tables/table"))
    existing_tables = set(re.findall(r'<table [^>]*\bname="([^"]+)"', tables_text))
    next_rid = max(nums(r'Id="rId(\d+)"', rels)) + 1
    next_sheet_id = max(nums(r'sheetId="(\d+)"', wb)) + 1
    next_sheet_file = max(nums(r"xl/worksheets/sheet(\d+)\.xml", "\n".join(parts))) + 1
    next_table_file = max(nums(r"xl/tables/table(\d+)\.xml", "\n".join(parts))) + 1
    next_qt_file = max(nums(r"xl/queryTables/queryTable(\d+)\.xml", "\n".join(parts))) + 1
    next_table_id = max(nums(r'<table [^>]*\bid="(\d+)"', tables_text)) + 1
    next_conn_id = max(nums(r'<connection id="(\d+)"', conns)) + 1
    next_ext = max(nums(r"ExternalData_(\d+)", wb + "".join(v.decode("utf-8", "ignore") for k, v in parts.items() if k.startswith("xl/queryTables/")))) + 1
    sheet_index = len(re.findall(r"<sheet ", wb))

    new_sheets, new_rels, new_defs, new_conns, new_ct = [], [], [], [], []
    for name, _, _ in OUTPUT_SHEETS:
        tname = table_name(name)
        if tname in existing_tables or name in re.findall(r'<sheet name="([^"]+)"', wb):
            raise SystemExit(f"שם תפוס: {name}")
        sf, tf, qf = next_sheet_file, next_table_file, next_qt_file
        rid, cid, tid, ext = next_rid, next_conn_id, next_table_id, f"ExternalData_{next_ext}"
        loc = name if re.fullmatch(r"\w+", name) else f"&quot;{escape(name)}&quot;"
        guid = lambda: "{" + str(uuid.uuid4()).upper() + "}"

        parts[f"xl/worksheets/sheet{sf}.xml"] = (
            f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            f'<worksheet xmlns="{XQ}" xmlns:r="{REL}"><dimension ref="A1:A2"/>'
            f'<sheetViews><sheetView rightToLeft="1" workbookViewId="0"/></sheetViews>'
            f'<sheetFormatPr defaultRowHeight="13.8"/>'
            f'<sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>{PLACEHOLDER}</t></is></c></row></sheetData>'
            f'<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/>'
            f'<tableParts count="1"><tablePart r:id="rId1"/></tableParts></worksheet>').encode("utf-8")
        parts[f"xl/worksheets/_rels/sheet{sf}.xml.rels"] = (
            f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            f'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            f'<Relationship Id="rId1" Type="{REL}/table" Target="../tables/table{tf}.xml"/></Relationships>').encode("utf-8")
        parts[f"xl/tables/table{tf}.xml"] = (
            f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            f'<table xmlns="{XQ}" id="{tid}" name="{tname}" displayName="{tname}" ref="A1:A2" '
            f'tableType="queryTable" totalsRowShown="0"><autoFilter ref="A1:A2"/>'
            f'<tableColumns count="1"><tableColumn id="1" uniqueName="1" name="{PLACEHOLDER}" queryTableFieldId="1"/></tableColumns>'
            f'<tableStyleInfo name="TableStyleMedium7" showFirstColumn="0" showLastColumn="0" showRowStripes="1" showColumnStripes="0"/></table>').encode("utf-8")
        parts[f"xl/tables/_rels/table{tf}.xml.rels"] = (
            f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            f'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            f'<Relationship Id="rId1" Type="{REL}/queryTable" Target="../queryTables/queryTable{qf}.xml"/></Relationships>').encode("utf-8")
        parts[f"xl/queryTables/queryTable{qf}.xml"] = (
            f'<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            f'<queryTable xmlns="{XQ}" name="{ext}" connectionId="{cid}" autoFormatId="16" applyNumberFormats="0" '
            f'applyBorderFormats="0" applyFontFormats="0" applyPatternFormats="0" applyAlignmentFormats="0" applyWidthHeightFormats="0">'
            f'<queryTableRefresh nextId="2"><queryTableFields count="1">'
            f'<queryTableField id="1" name="{PLACEHOLDER}" tableColumnId="1"/></queryTableFields></queryTableRefresh></queryTable>').encode("utf-8")
        new_conns.append(
            f'<connection id="{cid}" keepAlive="1" name="Query - {escape(name)}" '
            f'description="Connection to the \'{escape(name)}\' query in the workbook." type="5" refreshedVersion="8" background="1" saveData="1">'
            f'<dbPr connection="Provider=Microsoft.Mashup.OleDb.1;Data Source=$Workbook$;Location={loc};Extended Properties=&quot;&quot;" '
            f'command="SELECT * FROM [{escape(name)}]"/></connection>')
        new_sheets.append(f'<sheet name="{escape(name)}" sheetId="{next_sheet_id}" r:id="rId{rid}"/>')
        new_rels.append(f'<Relationship Id="rId{rid}" Type="{REL}/worksheet" Target="worksheets/sheet{sf}.xml"/>')
        new_defs.append(f'<definedName name="{ext}" localSheetId="{sheet_index}" hidden="1">\'{escape(name)}\'!$A$1:$A$2</definedName>')
        new_ct += [
            f'<Override PartName="/xl/worksheets/sheet{sf}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
            f'<Override PartName="/xl/tables/table{tf}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml"/>',
            f'<Override PartName="/xl/queryTables/queryTable{qf}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.queryTable+xml"/>']
        next_rid += 1; next_sheet_id += 1; next_sheet_file += 1; next_table_file += 1; next_qt_file += 1
        next_table_id += 1; next_conn_id += 1; next_ext += 1; sheet_index += 1

    wb = wb.replace("</sheets>", "".join(new_sheets) + "</sheets>", 1)
    wb = wb.replace("</definedNames>", "".join(new_defs) + "</definedNames>", 1) if "</definedNames>" in wb \
        else wb.replace("</sheets>", "</sheets><definedNames>" + "".join(new_defs) + "</definedNames>", 1)
    parts["xl/workbook.xml"] = wb.encode("utf-8")
    parts["xl/_rels/workbook.xml.rels"] = rels.replace("</Relationships>", "".join(new_rels) + "</Relationships>").encode("utf-8")
    parts["xl/connections.xml"] = conns.replace("</connections>", "".join(new_conns) + "</connections>").encode("utf-8")
    parts["[Content_Types].xml"] = ct.replace("</Types>", "".join(new_ct) + "</Types>").encode("utf-8")


def main():
    check_only = "--check-only" in sys.argv
    zin = zipfile.ZipFile(SRC)
    new_item, section = patch_mashup(zin.read("customXml/item1.xml"))
    (PQ / "_Section1.m").write_text(section, encoding="utf-8")
    if check_only:
        print("נכתב", PQ / "_Section1.m")
        return

    parts = {n: (new_item if n == "customXml/item1.xml" else zin.read(n)) for n in zin.namelist()}
    prune_workbook(parts)
    add_loaded_tables(parts)
    write_app_xml(parts)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as zout:
        for n, data in parts.items():
            zout.writestr(n, data)
    print("נכתב", OUT)


if __name__ == "__main__":
    main()
