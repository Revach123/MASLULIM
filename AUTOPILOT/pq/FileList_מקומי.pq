// FileList_מקומי - הדוח האחרון לכל חברה ולכל סוג, מהתיקייה במחשב (הגדרות[תיקייה]).
// אותם כללי בחירה ואותן עמודות כמו FileList_GitHub.
let
    Src     = Folder.Files(הגדרות[#"תיקייה"]),
    Visible = Table.SelectRows(Src, each [Attributes]?[Hidden]? <> true),
    Sel     = Table.SelectColumns(Visible, {"Name", "Content", "Folder Path", "Date modified"}),
    WithPath = Table.AddColumn(Sel, "Path", each [Folder Path] & [Name], type text),
    Ren     = Table.RenameColumns(Table.RemoveColumns(WithPath, {"Folder Path"}), {{"Date modified", "Modified"}}),
    // אותו קובץ ביותר מתת-תיקייה אחת - פעם אחת
    Dedup   = Table.Distinct(Ren, {"Name"})
in
    fnבחירת_דוחות(Dedup)
