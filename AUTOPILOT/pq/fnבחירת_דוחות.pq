// בוחר את הדוח האחרון לכל חברה (LegalId) ולכל סוג. משותף לשתי הגרסאות (GitHub / מקומי).
// קלט: טבלה עם Name, Path, Content (binary), Modified (datetime או null).
// כללים:
//   1. הרבעון האחרון לפי QQYY בשם הקובץ: {LegalId}_{code}_{QQYY}[_{DocId}].xlsx
//   2. רק xlsx. zip הוא בדרך כלל דיווח מקדים; אם ברבעון מאוחר יותר יש רק zip - נבחר ה-xlsx הקודם
//      ועמודת "הערה" מציינת זאת.
//   3. כמה קבצים באותו רבעון (תיקונים): המסמך המאוחר ביותר לפי DocumentId מ-manifest.csv,
//      ואם אין - המספר שבסוף השם, ואחריו תאריך הקובץ.
(files as table) as table =>
let
    Types = #table(type table [Code = text, #"סוג דוח" = text], {
        {"gm", "גמל"},
        {"pn", "פנסיה"},
        {"in", "ביטוח"},
        {"ca", "הבטחת תשואה"}
    }),
    Digits = {"0".."9"},

    Parsed = Table.AddColumn(files, "P", (r) =>
        let
            name  = r[Name],
            ext   = Text.Lower(Text.AfterDelimiter(name, ".", {0, RelativePosition.FromEnd})),
            parts = Text.Split(Text.BeforeDelimiter(name, ".", {0, RelativePosition.FromEnd}), "_"),
            n     = List.Count(parts),
            per   = if n >= 3 then parts{2} else "",
            okPer = Text.Length(per) = 4 and Text.Select(per, Digits) = per,
            sfx   = if n >= 4 and Text.Select(parts{3}, Digits) = parts{3} and parts{3} <> "" then Number.From(parts{3}) else null
        in
            [Ext = ext, LegalId = parts{0}, Code = if n >= 2 then Text.Lower(parts{1}) else "",
             QQ = if okPer then Number.From(Text.Start(per, 2)) else null,
             YY = if okPer then Number.From(Text.End(per, 2)) else null,
             DocSuffix = sfx]),
    Expanded = Table.ExpandRecordColumn(Parsed, "P", {"Ext", "LegalId", "Code", "QQ", "YY", "DocSuffix"}),
    Valid = Table.SelectRows(Expanded, each
        List.Contains(Types[Code], [Code])
        and List.Contains({"xlsx", "zip"}, [Ext])
        and [QQ] <> null and [QQ] >= 1 and [QQ] <= 4),
    WithKey = Table.AddColumn(Valid, "SortKey", each [YY] * 10 + [QQ], Int64.Type),

    Man      = מניפסט,
    ManDocs  = Table.Distinct(Table.SelectColumns(Man, {"Name", "DocumentId", "StatusDate"}), {"Name"}),
    JoinDocs = Table.ExpandTableColumn(
                   Table.NestedJoin(WithKey, {"Name"}, ManDocs, {"Name"}, "M", JoinKind.LeftOuter),
                   "M", {"DocumentId", "StatusDate"}),
    WithDoc  = Table.AddColumn(JoinDocs, "DocId", each
                   (try Number.From([DocumentId]) otherwise null) ?? [DocSuffix] ?? 0, type number),

    Grouped = Table.Group(WithDoc, {"LegalId", "Code"}, {{"Pick", (t) =>
        let
            xl   = Table.SelectRows(t, each [Ext] = "xlsx"),
            best = Table.First(Table.Sort(xl, {{"SortKey", Order.Descending}, {"DocId", Order.Descending}, {"Modified", Order.Descending}})),
            note = if List.Max(t[SortKey]) > best[SortKey] then "קיים ZIP מרבעון מאוחר יותר - לא נכלל" else null
        in
            if best = null then null else best & [#"הערה" = note]
    }}),
    Picks = Table.FromRecords(List.RemoveNulls(Grouped[Pick]), null, MissingField.UseNull),

    ManNames = Table.Group(Table.SelectColumns(Man, {"LegalId", "ParentCorpName"}), {"LegalId"},
                   {{"שם חברה", each List.Last([ParentCorpName]), type text}}),
    WithType = Table.AddColumn(Picks, "סוג דוח", each Types{[Code = [Code]]}[#"סוג דוח"], type text),
    WithName = Table.ExpandTableColumn(
                   Table.NestedJoin(WithType, {"LegalId"}, ManNames, {"LegalId"}, "N", JoinKind.LeftOuter),
                   "N", {"שם חברה"}),
    WithCT     = Table.AddColumn(WithName, "CompanyType", each [LegalId] & "_" & [Code], type text),
    WithPeriod = Table.AddColumn(WithCT, "רבעון", each Text.From(2000 + [YY]) & "Q" & Text.From([QQ]), type text),
    WithAttr   = Table.AddColumn(WithPeriod, "Attributes", each [Hidden = false], type record),

    Result = Table.Sort(
        Table.SelectColumns(WithAttr, {"Name", "Content", "Attributes", "CompanyType", "LegalId", "Code", "סוג דוח",
                                       "שם חברה", "רבעון", "SortKey", "StatusDate", "Path", "הערה"}),
        {{"Code", Order.Ascending}, {"LegalId", Order.Ascending}})
in
    Result
