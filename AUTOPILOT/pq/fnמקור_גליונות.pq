// fnמקור_גליונות(cats) - גליונות המידע מהדוחות שב-FileList, אחרי נרמול, רק מהקטגוריות שב-cats
// (null = כל הגליונות). נפתחים ומעובדים רק הגליונות המבוקשים: כל שאילתה שמשתמשת בפונקציה עם הקטגוריות
// שלה, ולא בכל הגליונות של כל הדוחות. אחרת Refresh All מריץ את כל הנתונים פעם לכל שאילתה, במקביל, והזיכרון נגמר.
// מקור_גליונות - כל גליונות המידע מכל הדוחות ב-FileList, אחרי נרמול שמות גליונות ועמודות.
// פלט (כמו בגרסה הקודמת, כך שהשאילתות הקיימות ממשיכות לעבוד): Category, LegalId, מידע, Clean.
// Clean = טבלה נקייה של הגליון, עם מפתח (LegalId_מספר מסלול), סטטוס, וסוג דוח.
//
// הנרמול נבנה מסריקה של כל 1,055 הדוחות בריפו (AUTOPILOT/סריקה):
//   גליונות: רווחים, סיומת מספרית ("איגרות חוב2"), ושמות חלופיים ("מניות, מב""כ ויה""ש" וכו').
//   עמודות: רווחים/שבירת שורה, סוגריים הפוכים, "(רגל 1)" שנכתב "1 ... (רגל)", כתיב שונה,
//           ו-(בש"ח) בתבנית הישנה -> (באלפי ש"ח). עמודות כפולות מקבלות סיומת (2).
(cats as nullable list) as table =>
let
    TargetSheets = {
        "מזומנים ושווי מזומנים", "פיקדונות מעל 3 חודשים",
        "איגרות חוב", "איגרות חוב ממשלתיות", "ניירות ערך מסחריים",
        "מניות מבכ ויהש", "קרנות סל", "קרנות נאמנות", "קרנות השקעה",
        "כתבי אופציה", "אופציות", "חוזים עתידיים", "מוצרים מובנים",
        "הלוואות", "אפיק השקעה מובטח תשואה", "זכויות מקרקעין",
        "השקעה בחברות מוחזקות", "נכסים אחרים", "מסגרות אשראי",
        "יתרות התחייבות להשקעה",
        "לא סחיר איגרות חוב ממשלתיות", "לא סחיר איגרות חוב מיועדות",
        "לא סחיר ניירות ערך מסחריים", "לא סחיר איגרות חוב",
        "לא סחיר מניות מבכ ויהש", "לא סחיר כתבי אופציה",
        "לא סחיר אופציות", "לא סחיר נגזרים אחרים", "לא סחיר מוצרים מובנים"
    },
    SheetMap = {
        {"מניות, מב""כ ויה""ש",                 "מניות מבכ ויהש"},
        {"לא סחיר מניות, מב""כ ויה""ש",         "לא סחיר מניות מבכ ויהש"},
        {"מניות, מניות בכורה ויחידות השתת",    "מניות מבכ ויהש"},
        {"לא סחיר מניות, מניות בכורה ויחי",    "לא סחיר מניות מבכ ויהש"},
        {"יתרות התחייבויות להשקעה",            "יתרות התחייבות להשקעה"},
        {"יתרת התחייבות להשקעה",               "יתרות התחייבות להשקעה"},
        {"יתרות התחייבות להשקעה (2)",          "יתרות התחייבות להשקעה"},
        {"לא סחיר אגרות חוב ממשלתיות",         "לא סחיר איגרות חוב ממשלתיות"},
        {"לא סחיר אגרות חוב מיועדות",          "לא סחיר איגרות חוב מיועדות"},
        {"פקדונות מעל 3 חודשים",               "פיקדונות מעל 3 חודשים"}
    },
    ColMap = {
        {"בעל ענין/צד קשור",                              "בעל עניין/צד קשור"},
        {"מספר קופה/קרן/ח.פ.. עבור חברת ביטוח",           "מספר קופה/קרן/ח.פ. עבור חברת ביטוח"},
        {"מספר קופה/קרן/.ח.פ עבור חברת ביטוח",            "מספר קופה/קרן/ח.פ. עבור חברת ביטוח"},
        {"קרן/ח.פ. עבור חברת ביטוח/",                     "מספר קופה/קרן/ח.פ. עבור חברת ביטוח"},
        {"מספר מסלול/קרן/קופה",                           "מספר מסלול"},
        {"שווי הוגן (באלפי בש""ח)",                       "שווי הוגן (באלפי ש""ח)"},
        {"שווי הוגן (אלפי בש""ח)",                        "שווי הוגן (באלפי ש""ח)"},
        {"NAV",                                           "NAV (במטבע הדיווח של קרן ההשקעה)"},
        {"NAV(במטבע הדיווח של קרן ההשקעה)",               "NAV (במטבע הדיווח של קרן ההשקעה)"},
        {"נכס בסיס(כתב אופציה)",                          "נכס בסיס (כתב אופציה)"},
        {"מספר מזהה מנפיק",                               "מספר מנפיק"},
        {"שווי הנכסים באפיק",                             "שווי הנכסים באפיק (באלפי ש""ח)"},
        {"מטבע הפעילות",                                  "מטבע פעילות"},
        {"שם קרן ההשקעה",                                 "שם קרן השקעה"},
        {"תאריך העמדת מחויבות לקרן השקעה",                "תאריך העמדת התחייבות לקרן השקעה"},
        {"שם נכס",                                        "שם הנכס האחר"},
        {"פטקור מוביל",                                   "פקטור מוביל"},
        {"פטקור נוסף",                                    "פקטור נוסף"},
        {"Reset תדירות",                                  "תדירות Reset"},
        {"Counterparty - צד נגדי",                        "צד נגדי - Counterparty"},
        {"CSA - נספח התחשבנות בטחונות",                   "נספח התחשבנות בטחונות - CSA"},
        {"שיעור מנכסי ההשקעה (רגל 2)",                    "שיעור מנכסי אפיק ההשקעה (רגל 2)"},
        {"שיעור מסך אפיק ההשקעה (רגל 2)",                 "שיעור מסך נכסי ההשקעה (רגל 2)"},
        {"שער חליפין2",                                   "שער חליפין (רגל 2)"}
    },
    PctCol   = "שיעור מסך נכסי ההשקעה",
    Digits   = {"0".."9"},
    Bidi     = List.Transform({8206, 8207, 8234, 8235, 8236, 8237, 8238, 8294, 8295, 8296, 8297}, Character.FromNumber),
    WS       = {" ", Character.FromNumber(160), "#(cr)", "#(lf)", "#(tab)"},

    Lookup   = (map as list, k as text) as text =>
                   let hit = List.Select(map, each _{0} = k) in if List.IsEmpty(hit) then k else hit{0}{1},
    Squeeze  = (t as text) as text => Text.Combine(List.Select(Text.SplitAny(t, Text.Combine(WS)), each _ <> ""), " "),
    AsText   = (v as any) as text => if v = null then "" else (try Text.From(v) otherwise ""),

    CanonSheet = (name as text) as text =>
        let
            n1 = Lookup(SheetMap, Squeeze(name)),
            n2 = if List.Contains(TargetSheets, n1) then n1 else Text.Trim(Text.TrimEnd(n1, Digits))
        in
            Lookup(SheetMap, n2),

    NormCol = (h as any) as text =>
        let
            t1 = Squeeze(Text.Remove(AsText(h), Bidi)),
            // סוגריים הפוכים: "(ערך נקוב (יחידות" -> "ערך נקוב (יחידות)", "(1 X (רגל" -> "X (רגל 1)"
            opens  = List.Count(Text.PositionOf(t1, "(", Occurrence.All)),
            closes = List.Count(Text.PositionOf(t1, ")", Occurrence.All)),
            t2 = if Text.StartsWith(t1, "(") and opens > closes then
                     let
                         rest = Text.Trim(Text.Range(t1, 1)),
                         lead = Text.Combine(List.FirstN(Text.ToList(rest), each List.Contains(Digits, _))),
                         body = Text.Trim(Text.Range(rest, Text.Length(lead)))
                     in
                         body & (if lead = "" then "" else " " & lead) & ")"
                 else t1,
            // "1 מספר עסקה (רגל)" -> "מספר עסקה (רגל 1)"
            tok = Text.Split(t2, " "),
            t3 = if Text.EndsWith(t2, " (רגל)") and List.Count(tok) > 2 and tok{0} <> "" and Text.Select(tok{0}, Digits) = tok{0}
                 then Text.Combine(List.RemoveLastN(List.Skip(tok, 1), 1), " ") & " (רגל " & tok{0} & ")"
                 else t2,
            t4 = Text.Replace(Text.Replace(t3, "(בש""ח)", "(באלפי ש""ח)"), "(נטו בש""ח)", "(נטו באלפי ש""ח)")
        in
            Lookup(ColMap, t4),

    IsJunk = (n as text) as logical =>
        n = "" or Text.StartsWith(n, "עמודה") or Text.StartsWith(n, "Column")
        or List.Contains({"capsule", "None", "תא ללא תוכן, המשך בתא הבא"}, n)
        or Text.StartsWith(n, "סוף מידע") or Text.StartsWith(n, "סוף צידי") or Text.StartsWith(n, "תחילת מידע")
        or Text.Contains(n, "הגעת לשדה האחרון"),

    // ערכי מילוי של תבנית הדיווח (נמצאו בסריקת כל הקבצים) - מוחלפים ב-null בכל תא
    PlaceholderExact = {"ריק במקור", "תא ללא תוכן, המשך בתא הבא", "הגעת לשדה האחרון בשורה זו",
                        "שורה זו ריקה", "סוף מידע", "סוף טבלה", "סוף מידע טבלה", "--סוף גליון--"},
    PlaceholderPrefix = {"סוף מידע", "סוף טבלה", "סוף צידי", "תחילת מידע", "--סוף", "הגעת לשדה האחרון"},
    IsPlaceholderText = (t as text) as logical =>
        let x = Text.Trim(t) in
        List.Contains(PlaceholderExact, x) or List.AnyTrue(List.Transform(PlaceholderPrefix, each Text.StartsWith(x, _))),
    CleanCell = (v as any) as any => if v is text and IsPlaceholderText(v) then null else v,
    IsEmpty = (v as any) as logical => v = null or (v is text and Text.Trim(v) = ""),

    // שם הגוף המוסדי מגליון "עמוד פתיחה" של הדוח (שורת "יש לבחור את הגוף המוסדי:").
    // משמש לדוחות הבטחת תשואה, שאין להם פרטי מסלול ב-Masterlist.
    ReportCompany = (wb as table) as nullable text =>
        let
            s    = Table.SelectRows(wb, each [Kind] = "Sheet" and Text.Trim([Name]) = "עמוד פתיחה"),
            rows = if Table.IsEmpty(s) then {} else List.FirstN(Table.ToRows(s{0}[Data]), 30),
            hit  = List.First(List.Select(rows, (r) => List.AnyTrue(List.Transform(r, each _ is text and Text.Contains(_, "הגוף המוסדי")))), null),
            vals = if hit = null then {} else
                       List.Select(hit, each not IsEmpty(_) and not (_ is text and (IsPlaceholderText(_) or Text.Contains(_, "הגוף המוסדי"))))
        in
            if List.IsEmpty(vals) then null else Text.Trim(Text.From(List.Last(vals))),

    ErrRow = (legalId as text, reason as text) as table =>
        #table(type table [מפתח = text, #"סטטוס" = text, #"סיבה" = text], {{legalId & "_שגיאה", "שגיאה", reason}}),

    // ── נרמול גליון: Data גולמי -> טבלה נקייה עם מפתח ──
    Norm = (data0 as table, legalId as text, reportType as text) as table =>
        let
            // כמו במקור: רק 63 העמודות הראשונות (יש קבצים עם אלפי עמודות ריקות; הטבלה הרחבה ביותר מסתיימת בעמודה 54)
            data63 = Table.SelectColumns(data0, List.FirstN(Table.ColumnNames(data0), 63)),
            // תאי שגיאה בקובץ המקור (#N/A, #VALUE! ...) -> ריק, אחרת כל השאילתה נכשלת ב-DataFormat.Error
            noErr  = Table.ReplaceErrorValues(data63, List.Transform(Table.ColumnNames(data63), each {_, null})),
            // שורות ריקות אחרי סוף הנתונים לא נכנסות (סינון מספר מסלול למטה), עמודות - תקרת 63 וחיתוך
            // בעמודת האחוז. הגודל המוצהר בקובץ לא נקרא (InferSheetDimensions). אין צורך לחצוץ את כל הגליון לזיכרון.
            data   = noErr,
            cols0  = Table.ColumnNames(data),
            // תחילת הטבלה לא תמיד ב-A1. כמו במקור: חיפוש רק ב-15 השורות וב-6 העמודות הראשונות
            // (בכל הדוחות הכותרת מגיעה לכל היותר לשורה 10, עמודה C).
            scanN  = List.Min({6, List.Count(cols0)}),
            top    = Table.FirstN(data, 15),
            scan   = Table.ToRows(Table.SelectColumns(top, List.FirstN(cols0, scanN))),
            byTrack = List.PositionOf(
                         List.Transform(scan, (r) => List.AnyTrue(List.Transform(r, each Text.Contains(AsText(_), "מספר מסלול")))),
                         true),
            // גיבוי: קבצים שבהם כותרות שתי העמודות הראשונות ריקות (למשל 570005850) -
            // מזהים את שורת הכותרות לפי "שיעור מסך נכסי ההשקעה" (העמודה האחרונה בכל טבלה)
            byPct  = List.PositionOf(
                         List.Transform(Table.ToRows(top), (r) => List.Contains(List.Transform(r, NormCol), PctCol)),
                         true),
            hdrIdx = if byTrack <> -1 then byTrack else byPct,
            out =
                if hdrIdx = -1 then ErrRow(legalId, "לא נמצאה שורת כותרות")
                else
                let
                    namesA  = List.Transform(Record.FieldValues(Table.Skip(data, hdrIdx){0}), NormCol),
                    lead    = List.Count(List.FirstN(namesA, each _ = "")),
                    names0  = if byTrack = -1 and lead >= 2
                              then List.FirstN(namesA, lead - 2)
                                   & {"מספר קופה/קרן/ח.פ. עבור חברת ביטוח", "מספר מסלול"}
                                   & List.Skip(namesA, lead)
                              else namesA,
                    // חיתוך אחרי העמודה האחרונה של הטבלה (ההופעה הראשונה של "שיעור מסך נכסי ההשקעה")
                    pctPos  = List.PositionOf(names0, PctCol),
                    lastIdx = if pctPos = -1 then List.Count(names0) - 1 else pctPos,
                    idx     = List.Select({0..lastIdx}, each not IsJunk(names0{_})),
                    picked  = List.Transform(idx, each names0{_}),
                    dedup   = List.Accumulate(List.Positions(picked), {}, (acc, i) =>
                                  let
                                      n = picked{i},
                                      k = List.Count(List.Select(List.FirstN(picked, i), each _ = n))
                                  in
                                      acc & {if k = 0 then n
                                             else if n = "שער חליפין" then "שער חליפין (רגל 2)"
                                             else n & " (" & Text.From(k + 1) & ")"}),
                    final   = if List.Contains(dedup, "שער חליפין (רגל 2)")
                              then List.ReplaceValue(dedup, "שער חליפין", "שער חליפין (רגל 1)", Replacer.ReplaceValue)
                              else dedup,
                    srcCols = List.Transform(idx, each cols0{_}),
                    body    = Table.SelectColumns(Table.Skip(data, hdrIdx + 1), srcCols),
                    renamed = Table.RenameColumns(body, List.Zip({srcCols, final})),
                    res =
                        if not List.Contains(final, "מספר מסלול") then ErrRow(legalId, "אין עמודת 'מספר מסלול' אחרי נרמול")
                        else
                        let
                            cleaned  = Table.TransformColumns(renamed, List.Transform(final, each {_, CleanCell})),
                            descCols = List.RemoveItems(final, {"מספר קופה/קרן/ח.פ. עבור חברת ביטוח", "מספר מסלול", PctCol}),
                            f1 = Table.SelectRows(cleaned, each not IsEmpty([מספר מסלול])),
                            // כל שורה עם מספר מסלול ופרט כלשהו נכללת - גם בלי שיעור מנכסי ההשקעה (כל פיסת מידע נכנסת)
                            f2 = f1,
                            // שורה בלי שום פרט מלבד מספר מסלול/אחוז (למשל "ריק במקור" בכל התאים) - לא נכללת
                            f3 = if List.IsEmpty(descCols) then f2 else Table.SelectRows(f2, (r) => List.AnyTrue(List.Transform(descCols, (c) => not IsEmpty(Record.Field(r, c))))),
                            keyed  = Table.AddColumn(f3, "מפתח", each legalId & "_" & AsText([מספר מסלול]), type text),
                            status = Table.AddColumn(keyed, "סטטוס", each "מידע", type text)
                        in
                            Table.AddColumn(status, "סוג דוח", each reportType, type text)
                in
                    res
        in
            out,

    // ── פתיחת כל קובץ פעם אחת, סינון לרשימה הלבנה, נרמול ──
    Wanted = if cats = null then TargetSheets else List.Intersect({TargetSheets, cats}),
    Files = Table.SelectRows(FileList, each [Attributes]?[Hidden]? <> true),
    Open  = Table.AddColumn(Files, "Sheets", (f) =>
        let
            parts = Text.Split(Text.BeforeDelimiter(f[Name], "."), "_"),
            lid   = parts{0},
            rtype = Record.FieldOrDefault([gm = "גמל", pn = "פנסיה", #"in" = "ביטוח", ca = "הבטחת תשואה"], parts{1}, parts{1}),
            // InferSheetDimensions: גודל הגליון לפי התאים בפועל ולא לפי ה-dimension שבקובץ
            // כמו במקור: הקובץ נקרא פעם אחת (Binary.Buffer) ולא מחדש לכל גליון
            wb    = Excel.Workbook(Binary.Buffer(f[Content]), [DelayTypes = true, InferSheetDimensions = true]),
            sh    = Table.SelectRows(wb, each [Kind] = "Sheet"),
            withC = Table.AddColumn(sh, "Category", each CanonSheet([Name]), type text),
            keep  = Table.SelectRows(withC, each List.Contains(Wanted, [Category])),
            // הבטחת תשואה: שם החברה מהדוח עצמו (לא מ-Masterlist)
            corp  = if rtype = "הבטחת תשואה" and not Table.IsEmpty(keep) then (try ReportCompany(wb) otherwise null) else null,
            recs  = List.Transform(Table.ToRecords(keep), (s) =>
                let
                    a      = try Norm(s[Data], lid, rtype),
                    tbl0   = if a[HasError] then ErrRow(lid, "שגיאה: " & a[Error][Message]) else a[Value],
                    tbl    = if rtype = "הבטחת תשואה" and not a[HasError]
                             then Table.AddColumn(tbl0, "גוף מוסדי (דוח)", each corp, type nullable text) else tbl0,
                    status = if List.Contains(Table.ColumnNames(tbl), "סיבה") then "שגיאה" else "מידע"
                in
                    [Category = s[Category], LegalId = lid, #"מידע" = status, Clean = tbl])
        in
            Table.FromRecords(recs, type table [Category = text, LegalId = text, #"מידע" = text, Clean = table])),
    Combined = Table.Combine(Open[Sheets])
in
    Combined
