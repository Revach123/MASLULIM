// כשרות מסלולים - מהריפו revach (פרטי, דורש TokenRevach בשאילתה הגדרות):
//   data/tracks/kosher_certs.csv      -> גלאט הון, תשואה כהלכה, הרב דביר, הערה (לפי מספר מסלול)
//   data/tracks/ada_sheet_cache.json  -> עדה חרדית (לפי מספר מסלול)
// אותם מקורות ש-scripts/tracks/build_tracks.py ב-revach מאחד. "הכשר" = יש אם יש סימון כלשהו.
let
    Tok = הגדרות[TokenRevach],
    Get = (path as text) as binary =>
        if Tok = "" then error "חסר TokenRevach בשאילתה הגדרות (טוקן עם הרשאת קריאה לריפו revach)"
        else Web.Contents("https://api.github.com/repos/Revach123/revach/contents/" & path,
                 [Query = [ref = "main"],
                  Headers = [Accept = "application/vnd.github.raw", Authorization = "Bearer " & Tok]]),

    Certs0 = Table.PromoteHeaders(
                 Csv.Document(Get("data/tracks/kosher_certs.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
                 [PromoteAllScalars = true]),
    Certs1 = Table.TransformColumnNames(Certs0, each Text.Remove(_, {Character.FromNumber(65279)})),
    Certs2 = Table.SelectColumns(Certs1, {"מספר", "גלאט הון", "תשואה כהלכה", "הרב דביר", "הערה"}, MissingField.UseNull),
    Mark   = (v as any) as nullable text => if v = null or Text.Trim(Text.From(v)) = "" then null else "כן",
    Certs  = Table.SelectRows(
                 Table.TransformColumns(Certs2, {
                     {"מספר", each Text.Trim(Text.From(_ ?? "")), type text},
                     {"גלאט הון", Mark, type nullable text},
                     {"תשואה כהלכה", Mark, type nullable text},
                     {"הרב דביר", Mark, type nullable text}}),
                 each [מספר] <> ""),

    AdaRec = Json.Document(Get("data/tracks/ada_sheet_cache.json"))[data],
    Ada    = #table(type table [מספר = text, #"עדה חרדית" = text],
                 List.Transform(Record.FieldNames(AdaRec), each {Text.Trim(_), "כן"})),

    Keys   = List.Distinct(Certs[מספר] & Ada[מספר]),
    Base   = #table(type table [מספר = text], List.Transform(Keys, each {_})),
    J1 = Table.ExpandTableColumn(Table.NestedJoin(Base, {"מספר"}, Table.Distinct(Certs, {"מספר"}), {"מספר"}, "C", JoinKind.LeftOuter),
                                 "C", {"גלאט הון", "תשואה כהלכה", "הרב דביר", "הערה"}),
    J2 = Table.ExpandTableColumn(Table.NestedJoin(J1, {"מספר"}, Table.Distinct(Ada, {"מספר"}), {"מספר"}, "A", JoinKind.LeftOuter),
                                 "A", {"עדה חרדית"}),
    WithAny = Table.AddColumn(J2, "הכשר", each
                 if List.AnyTrue(List.Transform({[גלאט הון], [עדה חרדית], [תשואה כהלכה], [הרב דביר]}, (v) => v <> null))
                 then "יש" else "אין", type text),
    Ren    = Table.RenameColumns(WithAny, {{"מספר", "מספר מסלול"}, {"הערה", "הערת גלאט הון"}}),
    Result = Table.Sort(
                 Table.SelectColumns(Ren, {"מספר מסלול", "הכשר", "גלאט הון", "עדה חרדית", "תשואה כהלכה", "הרב דביר", "הערת גלאט הון"}),
                 {{"מספר מסלול", Order.Ascending}})
in
    Result
