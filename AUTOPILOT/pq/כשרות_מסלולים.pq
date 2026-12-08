// כשרות ברמת המסלול - מהטבלה "טבלת_כשרות_מסלולים" בגליון "כשרות מסלולים" (ממלאים ידנית).
// כל עמודה בטבלה חוץ מ-מפתח/חברה/שם מסלול/סוג מסלול נחשבת עמודת כשרות, ונכנסת לכל הגליונות
// בשם "מסלול - <שם העמודה>". אפשר להוסיף/לשנות עמודות כשרות בטבלה בלי לגעת בשאילתה.
let
    Src   = try Excel.CurrentWorkbook(){[Name = "טבלת_כשרות_מסלולים"]}[Content] otherwise #table({"מפתח"}, {}),
    Keep  = Table.SelectRows(Src, each [מפתח] <> null and Text.Trim(Text.From([מפתח])) <> ""),
    Typed = Table.TransformColumns(Keep, {{"מפתח", each Text.Trim(Text.From(_)), type text}}),
    Info  = {"מפתח", "חברה", "שם מסלול", "סוג מסלול"},
    KCols = List.RemoveItems(Table.ColumnNames(Typed), Info),
    Sel   = Table.SelectColumns(Typed, {"מפתח"} & KCols),
    Ren   = Table.RenameColumns(Sel, List.Transform(KCols, each {_, "מסלול - " & _})),
    Dist  = Table.Distinct(Ren, {"מפתח"})
in
    Dist
