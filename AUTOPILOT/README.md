# AUTOPILOT

`Autopilot חדש חדש_v2.xlsx` - קובץ העבודה (בתהליך).

## FileList.pq - הדוח האחרון לכל סוג, מ-GitHub

שאילתת Power Query שמחליפה את `FileList` הישן (שקרא תיקייה מקומית במחשב).
בכל Refresh היא קוראת את רשימת הקבצים של `reports/` בריפו, ובוחרת לכל חברה
(LegalId) ולכל סוג את הדוח האחרון:

| קוד | סוג |
|-----|-----|
| gm | גמל |
| pn | פנסיה |
| in | ביטוח |
| ca | הבטחת תשואה |

כללי הבחירה:
1. הרבעון האחרון לפי `QQYY` בשם הקובץ.
2. רק `xlsx`. אם ברבעון מאוחר יותר יש רק `zip` (דיווח מקדים), נבחר ה-xlsx הקודם
   ועמודת `הערה` מציינת זאת.
3. כמה קבצים באותו רבעון (תיקון, למשל `520042581_gm_0326_3272292.xlsx`):
   נבחר המסמך המאוחר ביותר לפי `DocumentId` מ-`manifest.csv`.

עמודות הפלט: `Name`, `Content` (הקובץ עצמו), `Attributes`, `CompanyType`, `SortKey`
(כמו ב-FileList הישן, כך ש`מקור_גליונות` ממשיכה לעבוד בלי שינוי), ובנוסף `LegalId`,
`סוג`, `Code`, `שם חברה`, `רבעון`, `StatusDate`, `Path`, `Url`, `הערה`.

### התקנה בקובץ

1. Data → Queries & Connections → לחיצה ימנית על `FileList` → Edit.
2. Home → Advanced Editor → למחוק הכל ולהדביק את תוכן `FileList.pq` → Done.
3. אם מופיעה הודעת פרטיות (Formula.Firewall): File → Options and settings →
   Query Options → Current Workbook → Privacy → "Ignore the Privacy Levels".

הריפו ציבורי, כך שאין צורך בטוקן. אם מופיעה שגיאת 403 (מגבלת 60 קריאות API לשעה
מאותה כתובת IP), אפשר להדביק טוקן בשורה `Token = ""`.
