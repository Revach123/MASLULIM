// גליון כשרות - גליון "כשרות" מקובץ הכשרות (הגדרות[קובץ כשרות]), נקרא פעם אחת לכל העמודות.
// הקובץ נקרא בגרסה השמורה האחרונה שלו. שורות/עמודות ריקות בסוף נחתכות.
let
    Book  = Excel.Workbook(File.Contents(הגדרות[#"קובץ כשרות"]), [DelayTypes = true, InferSheetDimensions = true]),
    Sheet = fnחיתוך_ריקים(Book{[Item = "כשרות", Kind = "Sheet"]}[Data])
in
    Table.Buffer(Sheet)
