// fnבנה_גליון - בונה גליון פלט אחד מכל הדוחות: כל העמודות מהקבצים, ובנוסף:
//   חברה, סוג דוח, סוג קרן, שם מסלול, סוג מסלול (מנורמל, מ-Masterlist), גליון מקור,
//   כשרות המסלול (עמודה לכל כשרות, מהשאילתה "כשרות מסלולים").
// kind:
//   "רגיל"         - בלי תוספות.
//   "קרנות"        - כשרות הקרן לכל שורה (מנתוני קרנות): עמודה לכל כשרות, ו"בפיקוח הרב דביר" (מקובץ הכשרות).
//   "אגח קונצרני"  - סחירות, סוג נייר, ורשימת הרב לוין / עדה / פתרון.
//   "אגח ממשלתי"   - סחירות, סדרה (שחר/גליל/גילון/מק"מ/מט"ח/ערד...), ורשימת הרב לוין / עדה / פתרון.
(cats as list, optional kind as nullable text) as table =>
let
    K = kind ?? "רגיל",
    WS = {" ", Character.FromNumber(160), "#(tab)"},
    Digits = {"0".."9"},
    AsText = (v as any) as text => if v = null then "" else (try Text.From(v) otherwise ""),
    AllDigits = (t as text) as logical => t <> "" and Text.Select(t, Digits) = t,

    // ── 1. איחוד הגליונות ──
    Src    = fnמקור_גליונות(cats),
    Good   = Table.SelectRows(Src, each [#"מידע"] = "מידע"),
    Tables = List.Transform(Table.ToRecords(Good), (r) =>
                 Table.AddColumn(Table.AddColumn(r[Clean], "גליון מקור", each r[Category], type text),
                                 "LegalId", each r[LegalId], type text)),
    Combined = if List.IsEmpty(Tables) then #table({"מפתח", "LegalId", "גליון מקור"}, {}) else Table.Combine(Tables),
    NoStatus = Table.RemoveColumns(Combined, {"סטטוס"}, MissingField.Ignore),

    // ── 2. פרטי מסלול מ-Masterlist (הטבלה בגליון Masterlist) ──
    // תאי שגיאה (#N/A וכו') בטבלאות המקור -> ריק. בלי זה Table.Buffer נכשל והטבלה כולה מוחלפת בריקה.
    NoErr  = (tbl as table) as table => Table.ReplaceErrorValues(tbl, List.Transform(Table.ColumnNames(tbl), each {_, null})),
    ML     = try Table.Buffer(NoErr(Excel.CurrentWorkbook(){[Name = "Masterlist"]}[Content]))
             otherwise #table({"מפתח", "סוג קרן", "חברה", "סוג מסלול", "שם מסלול"}, {}),
    MLsel  = Table.Distinct(Table.SelectColumns(ML, {"מפתח", "סוג קרן", "חברה", "סוג מסלול", "שם מסלול"}, MissingField.UseNull), {"מפתח"}),
    ByLid  = Table.Distinct(
                 Table.SelectRows(
                     Table.AddColumn(Table.SelectColumns(MLsel, {"מפתח", "חברה"}), "LegalId", each Text.BeforeDelimiter(AsText([מפתח]), "_"), type text),
                     each [חברה] <> null),
                 {"LegalId"}),
    J1 = Table.ExpandTableColumn(Table.NestedJoin(NoStatus, {"מפתח"}, MLsel, {"מפתח"}, "ML", JoinKind.LeftOuter),
                                 "ML", {"סוג קרן", "חברה", "סוג מסלול", "שם מסלול"}),
    J2 = Table.ExpandTableColumn(Table.NestedJoin(J1, {"LegalId"}, Table.SelectColumns(ByLid, {"LegalId", "חברה"}), {"LegalId"}, "C", JoinKind.LeftOuter),
                                 "C", {"חברה"}, {"חברה (לפי ח.פ.)"}),
    J3 = Table.RemoveColumns(
             Table.AddColumn(J2, "חברה_", each [חברה] ?? [#"חברה (לפי ח.פ.)"], type text),
             {"חברה", "חברה (לפי ח.פ.)"}),
    J4a = Table.RenameColumns(J3, {{"חברה_", "חברה"}}),

    // ── 2א. הבטחת תשואה: בלי שום פרט מ-Masterlist (מספרי המסלול שלהם אינם מסלולי גמל/פנסיה/ביטוח) ──
    //   סוג קרן = "הבטחת תשואה", שם מסלול / סוג מסלול ריקים, חברה = הגוף המוסדי מהדוח (בשם המקוצר מ-שמות_חברה).
    Names     = try List.Buffer(Table.ToRows(NoErr(שמות_חברה))) otherwise {},
    ShortName = (v as any) as nullable text =>
        if v = null then null else
        let t   = Text.From(v),
            hit = List.First(List.Select(Names, each _{0} <> null and _{0} <> "" and Text.Contains(t, Text.From(_{0}))), null)
        in  Text.Trim(if hit = null then t else Text.From(hit{1})),
    IsCA   = (r as record) as logical => Record.FieldOrDefault(r, "סוג דוח", null) = "הבטחת תשואה",
    CA1    = Table.AddColumn(J4a, "_ca", each IsCA(_), type logical),
    CA2    = Table.AddColumn(CA1, "חברה_", each if [_ca] then ShortName(Record.FieldOrDefault(_, "גוף מוסדי (דוח)", null)) else [חברה], type nullable text),
    CA3    = Table.AddColumn(CA2, "סוג קרן_", each if [_ca] then "הבטחת תשואה" else [סוג קרן], type nullable text),
    CA4    = Table.AddColumn(CA3, "שם מסלול_", each if [_ca] then null else [שם מסלול]),
    CA5    = Table.AddColumn(CA4, "סוג מסלול_", each if [_ca] then null else [סוג מסלול]),
    CA6    = Table.RemoveColumns(CA5, {"חברה", "סוג קרן", "שם מסלול", "סוג מסלול", "גוף מוסדי (דוח)"}, MissingField.Ignore),
    J4     = Table.RenameColumns(CA6, {{"חברה_", "חברה"}, {"סוג קרן_", "סוג קרן"}, {"שם מסלול_", "שם מסלול"}, {"סוג מסלול_", "סוג מסלול"}}),

    // ── 3. כשרות המסלול (מהשאילתה "כשרות מסלולים": קובץ הכשרות + גיליון העדה), לפי מספר מסלול ──
    KR     = try Table.Buffer(NoErr(#"כשרות מסלולים")) otherwise #table({"מספר מסלול"}, {}),
    KCols0 = List.RemoveItems(Table.ColumnNames(KR), {"מספר מסלול"}),
    KCols  = List.Transform(KCols0, each "מסלול - " & _),
    KT     = Table.RenameColumns(KR, List.Zip({KCols0, KCols})),
    // הבטחת תשואה: לא מצטרפת לכשרות מסלולים (מספר המסלול שלהם אינו מסלול ברשימות הכשרות)
    J4b    = Table.AddColumn(J4, "_trk", each if [_ca] then "#הבטחת תשואה" else AsText([מספר מסלול]), type text),
    J5     = Table.RemoveColumns(
                 Table.ExpandTableColumn(Table.NestedJoin(J4b, {"_trk"}, KT, {"מספר מסלול"}, "K", JoinKind.LeftOuter), "K", KCols),
                 {"_trk", "_ca"}),

    // ── 4. תוספות לפי סוג הגליון ──
    SecKey = (v as any) as record =>
        let
            raw  = Text.Upper(Text.Remove(AsText(v), WS)),
            isIL = Text.StartsWith(raw, "IL") and Text.Length(raw) = 12 and AllDigits(Text.Middle(raw, 2)),
            num  = if isIL then Number.From(Text.Middle(raw, 2, 9))
                   else if AllDigits(raw) and Text.Length(raw) <= 9 then Number.From(raw)
                   else null
        in
            [Raw = raw, Num = num, IsIsin = isIL or (Text.Length(raw) = 12 and not AllDigits(Text.Start(raw, 2)))],

    // קרנות: נתוני קרנות לפי מספר קרן (7 ספרות) או ISIN
    FundCols = {"כשר", "גלאט הון", "עדה חרדית", "תשואה כהלכה", "הרב דביר"},
    AddFunds = (t as table) as table =>
        let
            FR      = try Table.Buffer(NoErr(#"נתוני קרנות")) otherwise #table({"מספר קרן", "ISIN"} & FundCols, {}),
            FRsel   = Table.SelectColumns(FR, {"מספר קרן", "ISIN"} & FundCols, MissingField.UseNull),
            ByNum   = Table.Distinct(Table.SelectRows(
                          Table.AddColumn(FRsel, "k", each try Text.From(Int64.From([מספר קרן])) otherwise null, type text),
                          each [k] <> null), {"k"}),
            ByIsin  = Table.Distinct(Table.SelectRows(
                          Table.AddColumn(FRsel, "k", each if [ISIN] = null then null else Text.Upper(Text.Remove(Text.From([ISIN]), WS)), type text),
                          each [k] <> null and [k] <> ""), {"k"}),
            NumMap  = Record.FromList(List.Transform(Table.ToRecords(ByNum), each Record.SelectFields(_, FundCols)), ByNum[k]),
            IsinMap = Record.FromList(List.Transform(Table.ToRecords(ByIsin), each Record.SelectFields(_, FundCols)), ByIsin[k]),
            Empty   = Record.FromList(List.Repeat({null}, List.Count(FundCols)), FundCols),
            WithRec = Table.AddColumn(t, "_F", each
                          let
                              k   = SecKey(Record.FieldOrDefault(_, "מספר נייר ערך", null)),
                              // בקרנות ישראליות: 7 הספרות של מספר הקרן (בלי 00 וספרת הביקורת)
                              num = if k[Num] = null then null else Text.From(Number.Mod(k[Num], 10000000)),
                              hit = (if num = null then null else Record.FieldOrDefault(NumMap, num, null))
                                    ?? Record.FieldOrDefault(IsinMap, k[Raw], null)
                          in
                              hit ?? Empty),
            Exp     = Table.ExpandRecordColumn(WithRec, "_F", FundCols, List.Transform(FundCols, each "קרן - " & _)),
            // קרנות בפיקוח הרב דביר (עמודה I בגליון "כשרות"), לפי 7 הספרות של מספר הקרן
            Dvir    = try List.Buffer(#"קרנות בפיקוח הרב דביר"[#"מספר קרן"]) otherwise {},
            WithDvir = Table.AddColumn(Exp, "קרן - בפיקוח הרב דביר", each
                          let k = SecKey(Record.FieldOrDefault(_, "מספר נייר ערך", null)),
                              num = if k[Num] = null then null else Text.From(Number.Mod(k[Num], 10000000))
                          in if num <> null and List.Contains(Dvir, num) then "כן" else null, type nullable text)
        in
            WithDvir,

    // אג"ח: רשימת הרב לוין (מספר ניי"ע / ISIN) + עדה (מהאתר, ואם אין - מ-bonds_heter.json)
    AddBonds = (t as table) as table =>
        let
            LV      = try Table.Buffer(NoErr(#"רשימת הרב לוין")) otherwise
                          #table({"מספר ניי""ע", "isin", "אישור ת""ע", "קיים פתרון", "פירוט פתרון", "עדה (אתר)"}, {}),
            LVCols  = {"אישור ת""ע", "קיים פתרון", "פירוט פתרון", "עדה (אתר)"},
            LVnum   = Table.Distinct(Table.SelectRows(Table.AddColumn(LV, "k", each AsText([#"מספר ניי""ע"]), type text), each [k] <> ""), {"k"}),
            LVisin  = Table.Distinct(Table.SelectRows(Table.AddColumn(LV, "k", each Text.Upper(AsText([isin])), type text), each [k] <> ""), {"k"}),
            LVNumMap  = Record.FromList(List.Transform(Table.ToRecords(LVnum),  each Record.SelectFields(_, LVCols, MissingField.UseNull)), LVnum[k]),
            LVIsinMap = Record.FromList(List.Transform(Table.ToRecords(LVisin), each Record.SelectFields(_, LVCols, MissingField.UseNull)), LVisin[k]),

            BH      = try Table.Buffer(NoErr(#"אגח - היתר עסקה")) otherwise #table({"isin", "ada_status"}, {}),
            BHisin  = Table.Distinct(Table.SelectRows(Table.AddColumn(BH, "k", each Text.Upper(AsText(Record.FieldOrDefault(_, "isin", null))), type text), each [k] <> ""), {"k"}),
            AdaMap  = Record.FromList(List.Transform(Table.ToRecords(BHisin), each Record.FieldOrDefault(_, "ada_status", null)), BHisin[k]),

            WithRec = Table.AddColumn(t, "_B", each
                          let
                              k   = SecKey(Record.FieldOrDefault(_, "מספר נייר ערך", null)),
                              lv  = (if k[IsIsin] then Record.FieldOrDefault(LVIsinMap, k[Raw], null) else null)
                                    ?? (if k[Num] = null then null else Record.FieldOrDefault(LVNumMap, Text.From(k[Num]), null)),
                              ada = (if lv = null then null else lv[#"עדה (אתר)"])
                                    ?? (if k[IsIsin] then Record.FieldOrDefault(AdaMap, k[Raw], null) else null)
                          in
                              [#"היתר עסקה - הרב לוין" = if lv = null then null else lv[#"אישור ת""ע"],
                               #"רשימת העדה"           = ada,
                               #"קיים פתרון"           = if lv = null then null else lv[#"קיים פתרון"],
                               #"פירוט פתרון"          = if lv = null then null else lv[#"פירוט פתרון"]]),
            Exp     = Table.ExpandRecordColumn(WithRec, "_B", {"היתר עסקה - הרב לוין", "רשימת העדה", "קיים פתרון", "פירוט פתרון"})
        in
            Exp,

    Tradability = (t as table) as table =>
        Table.AddColumn(t, "סחירות", each if Text.StartsWith([גליון מקור], "לא סחיר") then "לא סחיר" else "סחיר", type text),

    GovSeries = (r as record) as text =>
        let
            cat  = r[גליון מקור],
            m    = Text.Trim(AsText(Record.FieldOrDefault(r, "מאפיין עיקרי", null))),
            n    = AsText(Record.FieldOrDefault(r, "שם נייר ערך", null)),
            iss  = AsText(Record.FieldOrDefault(r, "שם מנפיק", null)),
            isIL = Text.Contains(n & " " & iss, "ישראל") or Text.Contains(Text.Upper(n & " " & iss), "ISRAEL")
        in
            if cat = "לא סחיר איגרות חוב מיועדות" then
                (if Text.Contains(m, "ערד") then "ערד" else if m = "" then "מיועדות - אחר" else m)
            else if Text.Contains(m, "מק""מ") or Text.Contains(n, "מ.ק.מ") or Text.Contains(n, "מק""מ") or Text.Contains(n, "מקמ") or Text.Contains(n, "מלווה קצר") then "מק""מ"
            else if Text.Contains(m, "ריבית משתנה") or Text.Contains(n, "משתנה") then "גילון (ריבית משתנה)"
            else if Text.StartsWith(m, "צמוד למדד") or (Text.Contains(n, "צמוד") and not Text.Contains(n, "מט")) then "גליל (צמוד מדד)"
            else if Text.StartsWith(m, "לא צמוד") or Text.Contains(n, "שקל") then "שחר (שקלי קבוע)"
            else if Text.Contains(m, "מט""ח") then (if isIL then "ממשלת ישראל - מט""ח" else "ממשלה זרה")
            else "אחר",

    Extra =
        if K = "קרנות" then AddFunds(J5)
        else if K = "אגח קונצרני" then
            AddBonds(Table.AddColumn(Tradability(J5), "סוג נייר", each
                if Text.Contains([גליון מקור], "ניירות ערך מסחריים") then "ני""ע מסחרי" else "אג""ח", type text))
        else if K = "אגח ממשלתי" then
            AddBonds(Table.AddColumn(Tradability(J5), "סדרה", each GovSeries(_), type text))
        else J5,

    // ── 5. סדר עמודות: פרטי מסלול וכשרות קודם, אחר כך כל עמודות הקובץ ──
    Front = {"חברה", "סוג דוח", "סוג קרן", "מספר מסלול", "שם מסלול", "סוג מסלול", "מפתח", "גליון מקור",
             "סחירות", "סוג נייר", "סדרה"} & KCols,
    NoLid  = Table.RemoveColumns(Extra, {"LegalId"}, MissingField.Ignore),
    Result = Table.ReorderColumns(NoLid,
                 List.Select(Front, each List.Contains(Table.ColumnNames(NoLid), _))
                 & List.Select(Table.ColumnNames(NoLid), each not List.Contains(Front, _)))
in
    Result
