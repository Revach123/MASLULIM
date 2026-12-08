// manifest.csv מהריפו: DocumentId (להכרעה בין כמה דוחות באותו רבעון) ושם החברה.
// אם אין אינטרנט - טבלה ריקה, והבחירה נופלת למספר שבסוף שם הקובץ ולתאריך הקובץ.
let
    S    = הגדרות,
    Auth = if S[Token] = "" then [] else [Authorization = "Bearer " & S[Token]],
    Url  = "https://raw.githubusercontent.com/" & S[Owner] & "/" & S[Repo] & "/" & S[Branch] & "/manifest.csv",
    Empty = #table(type table [path = text, DocumentId = text, LegalId = text, ParentCorpName = text, StatusDate = text], {}),
    Raw  = try Table.Buffer(Table.PromoteHeaders(
               Csv.Document(Web.Contents(Url, [Headers = Auth]),
                            [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
               [PromoteAllScalars = true]))
           otherwise Empty,
    NoBom = Table.TransformColumnNames(Raw, each Text.Remove(_, {Character.FromNumber(65279)})),
    Sel   = Table.SelectColumns(NoBom, {"path", "DocumentId", "LegalId", "ParentCorpName", "StatusDate"}, MissingField.UseNull),
    WithName = Table.AddColumn(Sel, "Name", each List.Last(Text.Split([path] ?? "", "/")), type text)
in
    WithName
