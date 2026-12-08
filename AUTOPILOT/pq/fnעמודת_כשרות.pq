// fnעמודת_כשרות - רשימת המספרים בעמודה אחת בגליון "כשרות" בקובץ הכשרות המקומי (הגדרות[קובץ כשרות]).
// כל עמודה בגליון היא רשימה עצמאית; הכותרת ושורות ריקות מסוננות (נשארים רק תאים שהם מספר שלם).
// הצבעים בגליון לא נקראים. הקובץ נקרא בגרסה השמורה האחרונה שלו.
(letter as text) as list =>
let
    Book   = Excel.Workbook(File.Contents(הגדרות[#"קובץ כשרות"]), [DelayTypes = true, InferSheetDimensions = true]),
    Sheet  = fnחיתוך_ריקים(Book{[Item = "כשרות", Kind = "Sheet"]}[Data]),
    Cols   = Table.ColumnNames(Sheet),
    Idx    = Character.ToNumber(Text.Upper(letter)) - 65,
    Values = if Idx < List.Count(Cols) then Table.Column(Sheet, Cols{Idx}) else {},
    AsKey  = (v as any) as nullable text =>
                 let t = if v = null then "" else Text.Trim(Text.From(v))
                 in if t <> "" and Text.Select(t, {"0".."9"}) = t then Text.From(Number.From(t)) else null
in
    // תא שגיאה (#N/A וכו') נחשב ריק
    List.Buffer(List.Distinct(List.RemoveNulls(List.Transform(Values, each try AsKey(_) otherwise null))))
