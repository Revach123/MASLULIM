// רשימת אג"ח לפי היתר עסקה (הרב לוין) ופתרונות - מהאתר. השאילתה ששלחת, עם שני שינויים:
//   - עמודה שחסרה באחת השורות לא מפילה את השאילתה (MissingField.UseNull).
//   - אם יש באתר שדה של רשימת העדה (ada_status / eda) - הוא נשמר בעמודה "עדה (אתר)".
let
    Src   = Json.Document(Web.Contents("https://revach.pages.dev/data/securities/site_table.json",
              [Query = [v = Text.From(Number.From(DateTime.LocalNow()))]])),
    T     = Table.FromRecords(Src[rows], null, MissingField.UseNull),
    EdaField = List.First(List.Intersect({{"ada_status", "eda_status", "eda", "ada", "in_eda"}, Table.ColumnNames(T)}), null),
    WithEda  = Table.AddColumn(T, "עדה (אתר)", each if EdaField = null then null else Record.Field(_, EdaField)),
    Sel   = Table.SelectColumns(WithEda, {"security_id", "isin", "security_name", "company_name", "heter_iska", "has_solution", "solution_text", "עדה (אתר)"}, MissingField.UseNull),
    Ren   = Table.RenameColumns(Sel, {
              {"security_id", "מספר ניי""ע"},
              {"heter_iska", "אישור ת""ע"},
              {"has_solution", "קיים פתרון"},
              {"solution_text", "פירוט פתרון"}}),
    Typed = Table.TransformColumns(Ren, {{"מספר ניי""ע", each try Int64.From(_) otherwise null, Int64.Type}})
in
    Typed
