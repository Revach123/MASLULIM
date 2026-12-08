// fnחיתוך_ריקים - מסיר שורות ועמודות ריקות שאחרי סוף הנתונים בגליון (או CSV).
// יש קבצים שהגליון בהם מוגדר עד שורה 1,048,576 או עמודה 16,384, או שיש בהם אלפי שורות/עמודות ריקות
// (מעוצבות בלבד). בלי החיתוך כל השלבים הבאים רצים על כל התאים הריקים האלה.
//   maxCols (לא חובה) - תקרת עמודות לפני הבדיקה.
// רק מהסוף: שורות/עמודות ריקות בתוך הנתונים נשארות, כך שמיקום הכותרות ואותיות העמודות לא משתנים.
// תא ריק = null או טקסט של רווחים בלבד. תא שגיאה נחשב תוכן (מטופל בשאילתה שקוראת).
(t as table, optional maxCols as nullable number) as table =>
let
    cols0   = Table.ColumnNames(t),
    capped  = if maxCols = null then t else Table.SelectColumns(t, List.FirstN(cols0, maxCols)),
    buf     = Table.Buffer(capped),
    HasVal  = (v as any) as logical => try not (v = null or (v is text and Text.Trim(v) = "")) otherwise true,
    rowFlag = List.Buffer(List.Transform(Table.ToRows(buf), (r) => List.AnyTrue(List.Transform(r, HasVal)))),
    lastRow = List.PositionOf(rowFlag, true, Occurrence.Last),
    rowsCut = Table.FirstN(buf, lastRow + 1),
    names   = Table.ColumnNames(rowsCut),
    colFlag = List.Transform(names, (c) => List.AnyTrue(List.Transform(Table.Column(rowsCut, c), HasVal))),
    lastCol = List.PositionOf(colFlag, true, Occurrence.Last),
    out     = Table.SelectColumns(rowsCut, List.FirstN(names, lastCol + 1))
in
    out
