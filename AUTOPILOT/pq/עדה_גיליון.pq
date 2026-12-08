// עדה - מסלולים ברשימת העדה, מהגיליון של העדה ב-Google Sheets (השאילתה ששלחת; נוסף רק חיתוך שורות/עמודות ריקות בסוף).
let
    // בניית כתובת הייצוא ל-CSV
    SourceUrl = "https://docs.google.com/spreadsheets/d/1kxI8Edo2GLxU3uYkLw9Oy3aBfaDboeVEkk5c4kSCX1s/export?format=csv&gid=0",

    // שליפת התוכן מהאינטרנט
    Source = Web.Contents(SourceUrl),

    // פיענוח ה-CSV (קידוד 65001 הוא UTF-8 שתומך בעברית)
    CsvData = fnחיתוך_ריקים(Csv.Document(Source, [Delimiter=",", Encoding=65001, QuoteStyle=QuoteStyle.None])),

    // איתור שורת הכותרות לפי הערך "מוצר חיסכון" בעמודה הראשונה
    HeaderIndex = List.PositionOf(
                      Table.Column(CsvData, Table.ColumnNames(CsvData){0}),
                      "מוצר חיסכון"),
    HeaderRow   = Record.ToList(CsvData{HeaderIndex}),

    // הכותרות מוחלות על כל הטבלה, ושורת הכותרות עצמה מוסרת
    Renamed = Table.RenameColumns(CsvData,
                  List.Zip({Table.ColumnNames(CsvData), HeaderRow})),
    Body    = Table.RemoveRows(Renamed, HeaderIndex, 1),

    #"Filtered Rows" = Table.SelectRows(Body, each [#"מס' מסלול"] <> null and [#"מס' מסלול"] <> ""),
    #"Removed Columns" = Table.RemoveColumns(#"Filtered Rows",{"מוצר חיסכון", "שם החברה", "שם מסלול ההשקעה", ""}, MissingField.Ignore),
    #"Added Conditional Column" = Table.AddColumn(#"Removed Columns", "Custom", each if [שינוי במסלול] = "מסלול חדש" then [#"מס' מסלול"] else null),
    #"Removed Columns1" = Table.RemoveColumns(#"Added Conditional Column",{"שינוי במסלול"}),
    #"Renamed Columns" = Table.RenameColumns(#"Removed Columns1",{{"Custom", "מסלולים חדשים"}}),
    #"Changed Type" = Table.TransformColumnTypes(#"Renamed Columns",{{"מס' מסלול", Int64.Type}, {"מסלולים חדשים", Int64.Type}}),
    // ערך שאינו מספר (#N/A וכו') -> ריק, ושורה בלי מספר מסלול לא נכללת
    NoErr = Table.ReplaceErrorValues(#"Changed Type", List.Transform(Table.ColumnNames(#"Changed Type"), each {_, null})),
    Valid = Table.SelectRows(NoErr, each [#"מס' מסלול"] <> null)
in
    Valid
