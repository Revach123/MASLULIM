// כשרות מסלולים - מקומי: גליון "כשרות" בקובץ הכשרות (הגדרות[קובץ כשרות]) + העדה מהגיליון של העדה.
//   D (גלה)  -> גלאט הון = "גל""ה"      E (הת"ע) -> גלאט הון = "הת""ע"  (מסלול בשתיהן: "גל""ה, הת""ע")
//   F (תכה)  -> תשואה כהלכה = "תכ""ה"   H (ראד)  -> הרב דביר
//   עדה חרדית -> מהשאילתה "עדה - גיליון" (Google Sheets), לא מעמודות A-C בקובץ.
//   I (ראד קרנות) -> בשאילתה "קרנות בפיקוח הרב דביר".  J (כתר) - לא נכלל.
let
    Glh  = fnעמודת_כשרות("D"),
    Hta  = fnעמודת_כשרות("E"),
    Tkh  = fnעמודת_כשרות("F"),
    Dvir = fnעמודת_כשרות("H"),
    Eda  = List.Buffer(List.Distinct(List.Transform(List.RemoveNulls(#"עדה - גיליון"[#"מס' מסלול"]), each Text.From(_)))),
    Keys = List.Distinct(Glh & Hta & Tkh & Dvir & Eda),
    Rows = List.Transform(Keys, (k) =>
        let
            glat = Text.Combine(List.RemoveNulls({
                       if List.Contains(Glh, k) then "גל""ה" else null,
                       if List.Contains(Hta, k) then "הת""ע" else null}), ", ")
        in
            {k, "יש",
             if glat = "" then null else glat,
             if List.Contains(Eda, k) then "עדה" else null,
             if List.Contains(Tkh, k) then "תכ""ה" else null,
             if List.Contains(Dvir, k) then "הרב דביר" else null}),
    T = #table(type table [#"מספר מסלול" = text, #"הכשר" = text, #"גלאט הון" = nullable text,
                           #"עדה חרדית" = nullable text, #"תשואה כהלכה" = nullable text, #"הרב דביר" = nullable text],
               Rows)
in
    Table.Sort(T, {{"מספר מסלול", Order.Ascending}})
