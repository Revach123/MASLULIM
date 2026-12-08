// FileList - הדוח האחרון לכל חברה ולכל סוג, ישירות מ-GitHub (Revach123/MASLULIM)
//
// מחליף את FileList הישן (Folder.Files על תיקייה מקומית). מחזיר את העמודות
// שהשאילתות הקיימות משתמשות בהן - Name, Content, Attributes, CompanyType, SortKey -
// ועוד עמודות מידע. כל Refresh מושך את המצב העדכני של הריפו.
//
// סוגים: gm=גמל, pn=פנסיה, in=ביטוח, ca=הבטחת תשואה (טבלת Types למטה).
//
// כללי הבחירה, לכל LegalId + סוג:
//   1. הרבעון האחרון (לפי QQYY בשם הקובץ).
//   2. רק קבצי xlsx (zip הוא בדרך כלל דיווח מקדים שמוחלף ב-xlsx יום-יומיים אחר כך).
//      אם ברבעון מאוחר יותר יש רק zip - נבחר ה-xlsx הקודם ועמודת "הערה" מציינת זאת.
//   3. כמה קבצים באותו רבעון (תיקונים, למשל 520042581_gm_0326_3272292.xlsx) -
//      נבחר המסמך המאוחר ביותר לפי DocumentId מ-manifest.csv (או המספר שבסוף השם).
let
    Owner  = "Revach123",
    Repo   = "MASLULIM",
    Branch = "main",
    // לא חובה: הריפו ציבורי. אם מופיעה שגיאת 403 (מגבלה של 60 קריאות API לשעה) - הדבק טוקן.
    Token  = "",

    Types = #table(type table [Code = text, #"סוג" = text], {
        {"gm", "גמל"},
        {"pn", "פנסיה"},
        {"in", "ביטוח"},
        {"ca", "הבטחת תשואה"}
    }),

    AuthHeader = if Token = "" then [] else [Authorization = "Bearer " & Token],
    RawBase    = "https://raw.githubusercontent.com/" & Owner & "/" & Repo & "/" & Branch & "/",

    // ── 1. כל הקבצים תחת reports/ (קריאת API אחת) ──
    Tree = Json.Document(Web.Contents(
        "https://api.github.com/repos/" & Owner & "/" & Repo & "/git/trees/" & Branch & ":reports?recursive=1",
        [Headers = [Accept = "application/vnd.github+json"] & AuthHeader])),
    Blobs  = List.Select(Tree[tree], (b) => b[type] = "blob"),
    Files0 = Table.FromRecords(List.Transform(Blobs, (b) => [Path = "reports/" & b[path], Size = b[size]])),

    // ── 2. פירוק שם הקובץ: {LegalId}_{code}_{QQYY}[_{DocId}].{ext} ──
    Parsed = Table.AddColumn(Files0, "P", (r) =>
        let
            name  = List.Last(Text.Split(r[Path], "/")),
            ext   = Text.Lower(Text.AfterDelimiter(name, ".", {0, RelativePosition.FromEnd})),
            parts = Text.Split(Text.BeforeDelimiter(name, ".", {0, RelativePosition.FromEnd}), "_"),
            n     = List.Count(parts),
            per   = if n >= 3 then parts{2} else "",
            qq    = if Text.Length(per) = 4 then (try Number.From(Text.Start(per, 2)) otherwise null) else null,
            yy    = if Text.Length(per) = 4 then (try Number.From(Text.End(per, 2)) otherwise null) else null,
            sfx   = if n >= 4 then (try Number.From(parts{3}) otherwise null) else null
        in
            [Name = name, Ext = ext, LegalId = parts{0}, Code = if n >= 2 then Text.Lower(parts{1}) else "",
             QQ = qq, YY = yy, DocSuffix = sfx]),
    Expanded = Table.ExpandRecordColumn(Parsed, "P",
        {"Name", "Ext", "LegalId", "Code", "QQ", "YY", "DocSuffix"}),
    Valid = Table.SelectRows(Expanded, each
        List.Contains(Types[Code], [Code])
        and List.Contains({"xlsx", "zip"}, [Ext])
        and [QQ] <> null and [QQ] >= 1 and [QQ] <= 4
        and [YY] <> null),
    // SortKey באותה נוסחה כמו ב-FileList הישן: YY*10 + QQ
    WithKey = Table.AddColumn(Valid, "SortKey", each [YY] * 10 + [QQ], Int64.Type),

    // ── 3. manifest.csv: DocumentId (לבחירה בין תיקונים) ושם החברה ──
    ManifestRaw = try Table.PromoteHeaders(
                      Csv.Document(Web.Contents(RawBase & "manifest.csv", [Headers = AuthHeader]),
                                   [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
                      [PromoteAllScalars = true])
                  otherwise #table({"path", "DocumentId", "LegalId", "ParentCorpName", "StatusDate"}, {}),
    Manifest = Table.TransformColumnNames(ManifestRaw, each Text.Remove(_, {Character.FromNumber(65279)})),
    ManDocs  = Table.SelectColumns(Manifest, {"path", "DocumentId", "StatusDate"}),
    ManNames = Table.Group(Table.SelectColumns(Manifest, {"LegalId", "ParentCorpName"}), {"LegalId"},
                   {{"שם חברה", each List.Last([ParentCorpName]), type text}}),

    JoinDocs = Table.ExpandTableColumn(
                   Table.NestedJoin(WithKey, {"Path"}, ManDocs, {"path"}, "M", JoinKind.LeftOuter),
                   "M", {"DocumentId", "StatusDate"}),
    WithDoc  = Table.AddColumn(JoinDocs, "DocId", each
                   (try Number.From([DocumentId]) otherwise null) ?? [DocSuffix] ?? 0, type number),

    // ── 4. בחירת הדוח האחרון לכל LegalId + סוג ──
    Grouped = Table.Group(WithDoc, {"LegalId", "Code"}, {{"Pick", (t) =>
        let
            xl   = Table.SelectRows(t, each [Ext] = "xlsx"),
            best = Table.First(Table.Sort(xl, {{"SortKey", Order.Descending}, {"DocId", Order.Descending}})),
            note = if List.Max(t[SortKey]) > best[SortKey] then "קיים ZIP מרבעון מאוחר יותר - לא נכלל" else null
        in
            if best = null then null else best & [#"הערה" = note]
    }}),
    Picks  = Table.FromRecords(List.RemoveNulls(Grouped[Pick]), null, MissingField.UseNull),

    // ── 5. עמודות פלט ──
    WithType    = Table.AddColumn(Picks, "סוג", each Types{[Code = [Code]]}[#"סוג"], type text),
    WithName    = Table.ExpandTableColumn(
                      Table.NestedJoin(WithType, {"LegalId"}, ManNames, {"LegalId"}, "N", JoinKind.LeftOuter),
                      "N", {"שם חברה"}),
    WithCT      = Table.AddColumn(WithName, "CompanyType", each [LegalId] & "_" & [Code], type text),
    WithPeriod  = Table.AddColumn(WithCT, "רבעון", each Text.From(2000 + [YY]) & "Q" & Text.From([QQ]), type text),
    WithUrl     = Table.AddColumn(WithPeriod, "Url", each RawBase & [Path], type text),
    WithContent = Table.AddColumn(WithUrl, "Content", each Web.Contents([Url], [Headers = AuthHeader]), type binary),
    WithAttr    = Table.AddColumn(WithContent, "Attributes", each [Hidden = false], type record),

    Result = Table.Sort(
        Table.SelectColumns(WithAttr, {"Name", "Content", "Attributes", "CompanyType", "LegalId", "סוג", "Code",
                                       "שם חברה", "רבעון", "SortKey", "StatusDate", "Path", "Url", "הערה"}),
        {{"Code", Order.Ascending}, {"LegalId", Order.Ascending}})
in
    Result
