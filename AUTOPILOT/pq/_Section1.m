section Section1;

shared #"ביטוח נט" = let
    // קריאה ל-API
    Source =
        Json.Document(
            Web.Contents(
                "https://data.gov.il/api/3/action/datastore_search?resource_id=c6c62cc7-fe02-4b18-8f3e-813abfbb4647&limit=32000"
            )
        ),

    result = Source[result],
    records = result[records],

    // הפיכת הרשומות לטבלה
    #"Converted to Table" =
        Table.FromList(
            records,
            Splitter.SplitByNothing(),
            null,
            null,
            ExtraValues.Error
        ),
    #"Expanded Column2" = Table.ExpandRecordColumn(#"Converted to Table", "Column1", {"FUND_ID", "FUND_NAME", "PARENT_COMPANY_NAME", "FUND_CLASSIFICATION", "REPORT_PERIOD", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "PARENT_COMPANY_LEGAL_ID"}, {"FUND_ID", "FUND_NAME", "PARENT_COMPANY_NAME", "FUND_CLASSIFICATION", "REPORT_PERIOD", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "PARENT_COMPANY_LEGAL_ID"}),

    // מיון – חובה לפני קיבוץ
    #"Sorted Rows" =
        Table.Sort(
            #"Expanded Column2",
            {
                {"FUND_ID", Order.Ascending},
                {"REPORT_PERIOD", Order.Ascending}
            }
        ),

    // קיבוץ – שמירת הרשומה האחרונה לכל FUND_ID
    #"Grouped Rows" =
        Table.Group(#"Sorted Rows",{"FUND_ID"},{{"Last",each Table.LastN(_, 1),type table}}),
    #"Expanded Last" = Table.ExpandTableColumn(#"Grouped Rows", "Last", {"FUND_NAME", "PARENT_COMPANY_ID", "PARENT_COMPANY_NAME", "FUND_CLASSIFICATION", "REPORT_PERIOD", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "MONTHLY_YIELD", "YEAR_TO_DATE_YIELD", "YIELD_TRAILING_3_YRS", "YIELD_TRAILING_5_YRS", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STANDARD_DEVIATION", "ALPHA", "SHARPE_RATIO", "LIQUID_ASSETS_PERCENT", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "PARENT_COMPANY_LEGAL_ID", "CURRENT_DATE"}, {"FUND_NAME", "PARENT_COMPANY_ID", "PARENT_COMPANY_NAME", "FUND_CLASSIFICATION", "REPORT_PERIOD", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "MONTHLY_YIELD", "YEAR_TO_DATE_YIELD", "YIELD_TRAILING_3_YRS", "YIELD_TRAILING_5_YRS", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STANDARD_DEVIATION", "ALPHA", "SHARPE_RATIO", "LIQUID_ASSETS_PERCENT", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "PARENT_COMPANY_LEGAL_ID", "CURRENT_DATE"}),
    #"Renamed Columns" = Table.RenameColumns(#"Expanded Last",{{"PARENT_COMPANY_LEGAL_ID", "MANAGING_CORPORATION_LEGAL_ID"}})
in
    #"Renamed Columns";

shared #"פנסיה נט" = let
    Source  = Json.Document(Web.Contents(
                  "https://data.gov.il/api/3/action/datastore_search",
                  [Query = [resource_id = "6d47d6b5-cb08-488b-b333-f1e717b1e1bd", limit = "32000"]]
              )),
    records = Source[result][records],
    tbl  = Table.FromList(records, Splitter.SplitByNothing(), null, null, ExtraValues.Error),
    cols = {"FUND_ID","FUND_NAME","FUND_CLASSIFICATION","MANAGING_CORPORATION","REPORT_PERIOD",
            "TOTAL_ASSETS","AVG_ANNUAL_MANAGEMENT_FEE","AVG_DEPOSIT_FEE","MONTHLY_YIELD",
            "YEAR_TO_DATE_YIELD","ACTUARIAL_ADJUSTMENT","AVG_ANNUAL_YIELD_TRAILING_3YRS",
            "AVG_ANNUAL_YIELD_TRAILING_5YRS","STOCK_MARKET_EXPOSURE","FOREIGN_EXPOSURE",
            "FOREIGN_CURRENCY_EXPOSURE","MANAGING_CORPORATION_LEGAL_ID"},
    exp   = Table.ExpandRecordColumn(tbl, "Column1", cols, cols),
    typed = Table.TransformColumns(exp, {{"REPORT_PERIOD", each fnNum(_), type nullable number}})
in
    typed;

shared #"גמל נט" = let
    Source = Json.Document(Web.Contents("https://data.gov.il/api/3/action/datastore_search?resource_id=a30dcbea-a1d2-482c-ae29-8f781f5025fb&limit=32000")),
    result = Source[result],
    records = result[records],
    #"Converted to Table" = Table.FromList(records, Splitter.SplitByNothing(), null, null, ExtraValues.Error),
    #"Expanded Column1" = Table.ExpandRecordColumn(#"Converted to Table", "Column1", {"FUND_ID", "FUND_NAME", "FUND_CLASSIFICATION", "MANAGING_CORPORATION", "REPORT_PERIOD", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID"}, {"FUND_ID", "FUND_NAME", "FUND_CLASSIFICATION", "MANAGING_CORPORATION", "REPORT_PERIOD", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID"}),
    #"Grouped Rows" = Table.Group(#"Expanded Column1", {"FUND_ID"},{
                {
                    "Last",
                    each Table.LastN(_, 1),
                    type table
                }
            }
        ),
    #"Expanded Last" = Table.ExpandTableColumn(#"Grouped Rows", "Last", {"FUND_NAME", "FUND_CLASSIFICATION", "CONTROLLING_CORPORATION", "MANAGING_CORPORATION", "REPORT_PERIOD", "INCEPTION_DATE", "TARGET_POPULATION", "SPECIALIZATION", "SUB_SPECIALIZATION", "DEPOSITS", "WITHDRAWLS", "INTERNAL_TRANSFERS", "NET_MONTHLY_DEPOSITS", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "MONTHLY_YIELD", "YEAR_TO_DATE_YIELD", "YIELD_TRAILING_3_YRS", "YIELD_TRAILING_5_YRS", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STANDARD_DEVIATION", "ALPHA", "SHARPE_RATIO", "LIQUID_ASSETS_PERCENT", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID", "CURRENT_DATE"}, {"FUND_NAME", "FUND_CLASSIFICATION", "CONTROLLING_CORPORATION", "MANAGING_CORPORATION", "REPORT_PERIOD", "INCEPTION_DATE", "TARGET_POPULATION", "SPECIALIZATION", "SUB_SPECIALIZATION", "DEPOSITS", "WITHDRAWLS", "INTERNAL_TRANSFERS", "NET_MONTHLY_DEPOSITS", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "MONTHLY_YIELD", "YEAR_TO_DATE_YIELD", "YIELD_TRAILING_3_YRS", "YIELD_TRAILING_5_YRS", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STANDARD_DEVIATION", "ALPHA", "SHARPE_RATIO", "LIQUID_ASSETS_PERCENT", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID", "CURRENT_DATE"})
in
    #"Expanded Last";

shared #"פרטי קופות" = let
    Source = Json.Document(Web.Contents("https://data.gov.il/api/3/action/datastore_search?resource_id=b5223cbc-e1b2-4503-a499-97cdcd7190d2&limit=32000")),
    result = Source[result],
    records = result[records],
    #"Converted to Table" = Table.FromList(records, Splitter.SplitByNothing(), null, null, ExtraValues.Error),
    #"Expanded Column1" = Table.ExpandRecordColumn(#"Converted to Table", "Column1", {"תחום", "ח.פ. של חברה", "שם חברה", "מספר קופה -אישור מס הכנסה", "שם קופה / קרן", "שם קצר - קופה / קרן", "מספר מסלול השקעה", "שם מסלול ארוך", "שם מסלול קצר", "סוג מסלול השקעה", "התמחות ראשית של מסלול", "התמחות משנית של מסלול", "תאריך עדכון אחרון"}, {"תחום", "ח.פ. של חברה", "שם חברה", "מספר קופה -אישור מס הכנסה", "שם קופה / קרן", "שם קצר - קופה / קרן", "מספר מסלול השקעה", "שם מסלול ארוך", "שם מסלול קצר", "סוג מסלול השקעה", "התמחות ראשית של מסלול", "התמחות משנית של מסלול", "תאריך עדכון אחרון"}),
    #"Reordered Columns" = Table.ReorderColumns(#"Expanded Column1",{"מספר מסלול השקעה", "מספר קופה -אישור מס הכנסה", "שם קופה / קרן", "תחום", "ח.פ. של חברה", "שם חברה", "שם קצר - קופה / קרן", "שם מסלול ארוך", "שם מסלול קצר", "סוג מסלול השקעה", "התמחות ראשית של מסלול", "התמחות משנית של מסלול", "תאריך עדכון אחרון"}),
    #"Replaced Value" = Table.ReplaceValue(#"Reordered Columns","חוסכים המעדיפים","",Replacer.ReplaceText,{"התמחות משנית של מסלול"}),
    חברה = Table.AddColumn(#"Replaced Value", "חברה", each let 
    currentValue = [#"שם חברה"] 
in 
    List.First(Table.SelectRows(שמות_חברה, each currentValue <> null and [Column1] <> null and [Column1] <> "" and Text.Contains(Text.From(currentValue), Text.From([Column1])))[Column2], null) ?? currentValue),
    #"Trimmed Text1" = Table.TransformColumns(חברה,{{"חברה", Text.Trim, type text}}),
    #"Sorted Rows" = Table.Sort(#"Trimmed Text1",{{"מספר מסלול השקעה", Order.Ascending}}),
           Replacements = {
        {"טווח קצר",      "כספי (שקלי)",        Replacer.ReplaceText},
        {"בינ""ל",        "אג""ח",              Replacer.ReplaceText},
        {"משולב מניות",   "אג""ח",              Replacer.ReplaceText},
        {"עד 10% מניות",  "אג""ח עד 10% מניות", Replacer.ReplaceText},
        {"מדד",           "צמוד מדד",           Replacer.ReplaceValue},
        {"מדדים גמיש",    "מדדים - גמיש",       Replacer.ReplaceText},
        {"שקלי",          "כספי (שקלי)",        Replacer.ReplaceValue},
        {"שיקלי",          "כספי (שקלי)",        Replacer.ReplaceValue},
        {"ממשלות",        "ממשלתי",             Replacer.ReplaceText},
        {"קוהורטות",        "תלוי גיל",             Replacer.ReplaceText}
    },

    AfterReplacements = List.Accumulate(
        Replacements,
        #"Sorted Rows",
        (state, rule) => Table.ReplaceValue(state, rule{0}, rule{1}, rule{2}, {"התמחות משנית של מסלול"})
    ),

    // ═══ 2. סינון שורות ריקות ═══
    Filtered = Table.SelectRows(AfterReplacements, each
        [מספר מסלול השקעה] <> null and [מספר מסלול השקעה] <> ""
    ),

    Result = Table.AddColumn(Filtered, "סוג מסלול", each
        let
            // ── מסלול לילד: התיאור שאחרי המקף ──
            isChild   = Text.Contains([שם מסלול קצר], "לילד") and Text.Contains([שם מסלול קצר], "-"),
            childName = Text.Trim(Text.Replace(Text.AfterDelimiter([שם מסלול קצר], "-"), "חוסכים המעדיפים", "")),

            // ── סיווג רגיל (כמו מקודם) ──
            sec = [התמחות משנית של מסלול],
            classification =
                if   sec = null or sec = "" or sec = "פאסיבי"  then [התמחות ראשית של מסלול]
                else if sec = "ממשלתי" or sec = "חו""ל"        then [התמחות ראשית של מסלול] & " " & sec
                else sec,

            txt   = [שם מסלול קצר],
            pos1  = Text.PositionOf(txt, "עד "),
            pos2  = Text.PositionOf(txt, "% מניות"),
            pct   = if pos1 = -1 or pos2 = -1 then null
                    else Text.Middle(txt, pos1, pos2 - pos1 + Text.Length("% מניות")),

            regular =
                if   Text.Contains(Text.Trim(classification), "%") then Text.Trim(classification)
                else Text.Trim(classification & " " & (pct ?? "")),

            // ── פלט: לילד → התיאור, אחרת → הסיווג הרגיל ──
            output = if isChild then childName else regular
        in
            output
    , type text),
     מפתח = Table.AddColumn(Result, "מפתח", each (Text.From([ח.פ. של חברה]) ?? "ריק") & "_" & (Text.From([מספר מסלול השקעה]) ?? "ריק")),
    #"Removed Other Columns" = Table.SelectColumns(מפתח,{"מספר מסלול השקעה", "מספר קופה -אישור מס הכנסה", "שם מסלול קצר", "חברה", "סוג מסלול", "מפתח"}),
    #"Reordered Columns1" = Table.ReorderColumns(#"Removed Other Columns",{"מספר מסלול השקעה", "חברה", "סוג מסלול", "שם מסלול קצר", "מספר קופה -אישור מס הכנסה", "מפתח"}),
    #"Removed Duplicates" = Table.Distinct(#"Reordered Columns1")
     
in
    #"Removed Duplicates";

shared ביטוח = let
    Source = #"ביטוח נט",
    #"Added Custom" = Table.AddColumn(Source, "Custom", each "ביטוח"),
    #"Removed Other Columns" = Table.SelectColumns(#"Added Custom",{"FUND_ID", "FUND_NAME", "PARENT_COMPANY_NAME", "FUND_CLASSIFICATION", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID", "Custom"}),
    #"Changed Type" = Table.TransformColumnTypes(#"Removed Other Columns",{{"FUND_ID", Int64.Type}, {"FUND_NAME", type text},  {"PARENT_COMPANY_NAME", type text}, {"FUND_CLASSIFICATION", type text}, {"TOTAL_ASSETS", type number}, {"AVG_ANNUAL_MANAGEMENT_FEE", type number}, {"AVG_DEPOSIT_FEE", type number}, {"YEAR_TO_DATE_YIELD", type number}, {"AVG_ANNUAL_YIELD_TRAILING_3YRS", type number}, {"AVG_ANNUAL_YIELD_TRAILING_5YRS", type number}, {"STOCK_MARKET_EXPOSURE", type number}, {"FOREIGN_EXPOSURE", type number}, {"FOREIGN_CURRENCY_EXPOSURE", type number}, {"MANAGING_CORPORATION_LEGAL_ID", Int64.Type}}),
    #"Renamed Columns" = Table.RenameColumns(#"Changed Type",{{"PARENT_COMPANY_NAME", "MANAGING_CORPORATION"}})
in
    #"Renamed Columns";

shared פנסיה = let
    Source = #"פנסיה נט",
    grp = Table.Group(Source, {"FUND_ID"},
              {{"Last", each Table.LastN(Table.Sort(_, {{"REPORT_PERIOD", Order.Ascending}}), 1), type table}}),
    lastCols = {"FUND_NAME","FUND_CLASSIFICATION","MANAGING_CORPORATION","REPORT_PERIOD","TOTAL_ASSETS",
                "AVG_ANNUAL_MANAGEMENT_FEE","AVG_DEPOSIT_FEE","YEAR_TO_DATE_YIELD",
                "AVG_ANNUAL_YIELD_TRAILING_3YRS","AVG_ANNUAL_YIELD_TRAILING_5YRS","STOCK_MARKET_EXPOSURE",
                "FOREIGN_EXPOSURE","FOREIGN_CURRENCY_EXPOSURE","MANAGING_CORPORATION_LEGAL_ID"},
    exp    = Table.ExpandTableColumn(grp, "Last", lastCols, lastCols),
    // רק קרנות שדיווחו מ-2024 ואילך = בדיוק מה שהמשיכה הישנה של 6d47d6b5 החזירה
    active = Table.SelectRows(exp, each [REPORT_PERIOD] <> null and [REPORT_PERIOD] >= 202401),
    // מקבלי קצבה → קידומת "למק""ק" מוזגת ל-FUND_CLASSIFICATION (זהה למקור)
    cond   = Table.AddColumn(active, "Custom", each if Text.Contains([FUND_NAME], "מקבלי קצבה") then "למק""ק" else null),
    merged = Table.CombineColumns(cond, {"Custom","FUND_CLASSIFICATION"}, Combiner.CombineTextByDelimiter(" ", QuoteStyle.None), "FUND_CLASSIFICATION.1"),
    ren    = Table.RenameColumns(merged, {{"FUND_CLASSIFICATION.1","FUND_CLASSIFICATION"}}),
    dom    = Table.AddColumn(ren, "Custom", each "פנסיה"),
    sel    = Table.SelectColumns(dom, {"FUND_ID","FUND_NAME","FUND_CLASSIFICATION","MANAGING_CORPORATION",
                "TOTAL_ASSETS","AVG_ANNUAL_MANAGEMENT_FEE","AVG_DEPOSIT_FEE","YEAR_TO_DATE_YIELD",
                "AVG_ANNUAL_YIELD_TRAILING_3YRS","AVG_ANNUAL_YIELD_TRAILING_5YRS","STOCK_MARKET_EXPOSURE",
                "FOREIGN_EXPOSURE","FOREIGN_CURRENCY_EXPOSURE","MANAGING_CORPORATION_LEGAL_ID","Custom"})
in
    sel;

shared ALL = let
    Source = #"גמל נט",
    #"Added Custom" = Table.AddColumn(Source, "Custom", each "גמל"),
    #"Removed Other Columns" = Table.SelectColumns(#"Added Custom",{"FUND_ID", "FUND_NAME", "FUND_CLASSIFICATION", "MANAGING_CORPORATION", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID", "Custom"}),
    #"Changed Type1" = Table.TransformColumnTypes(#"Removed Other Columns",{{"AVG_ANNUAL_MANAGEMENT_FEE", Percentage.Type}, {"AVG_DEPOSIT_FEE", Percentage.Type}}),
    #"Appended Query" = Table.Combine({#"Changed Type1", פנסיה, ביטוח}),
    #"Sorted Rows" = Table.Sort(#"Appended Query",{{"FUND_ID", Order.Ascending}}),
    #"Filtered Rows" = Table.SelectRows(#"Sorted Rows", each [FUND_ID] <> null and [FUND_ID] <> ""),
    #"חשיפה למניות" = Table.AddColumn(#"Filtered Rows", "חשיפה למניות", each if [STOCK_MARKET_EXPOSURE] = 0 then 0 else [STOCK_MARKET_EXPOSURE]/[TOTAL_ASSETS]),
    #"חשיפה למטח" = Table.AddColumn(#"חשיפה למניות", "חשיפה למטח", each if [FOREIGN_CURRENCY_EXPOSURE] = 0 then 0 else[FOREIGN_CURRENCY_EXPOSURE]/[TOTAL_ASSETS]),
    #"חשיפה לחול" = Table.AddColumn(#"חשיפה למטח", "חשיפה לחול", each if [FOREIGN_EXPOSURE] = 0 then 0 else [FOREIGN_EXPOSURE]/[TOTAL_ASSETS]),
    #"Changed Type" = Table.TransformColumnTypes(#"חשיפה לחול",{{"חשיפה למניות", Percentage.Type}, {"חשיפה למטח", Percentage.Type}, {"חשיפה לחול", Percentage.Type}, {"YEAR_TO_DATE_YIELD", Percentage.Type}, {"AVG_ANNUAL_YIELD_TRAILING_3YRS", Percentage.Type}, {"AVG_ANNUAL_YIELD_TRAILING_5YRS", Percentage.Type}}),
   #"Divided Columns" = Table.TransformColumns(#"Changed Type", {
    {"YEAR_TO_DATE_YIELD",            each _ / 100, Percentage.Type},
    {"AVG_ANNUAL_YIELD_TRAILING_3YRS", each _ / 100, Percentage.Type},
    {"AVG_ANNUAL_YIELD_TRAILING_5YRS", each _ / 100, Percentage.Type},
    {"AVG_ANNUAL_MANAGEMENT_FEE",      each _ / 100, type number},
    {"AVG_DEPOSIT_FEE",                each _ / 100, type number}
}),
    #"Merged Queries" = Table.NestedJoin(#"Divided Columns", {"FUND_CLASSIFICATION"}, סוג_מסלול, {"Column1"}, "Table1", JoinKind.LeftOuter),
    #"Expanded Table1" = Table.ExpandTableColumn(#"Merged Queries", "Table1", {"Column2"}, {"Column2"}),
    #"Renamed Columns" = Table.RenameColumns(#"Expanded Table1",{{"Column2", "סוג קרן"}}),
    #"Removed Columns" = Table.RemoveColumns(#"Renamed Columns",{"FUND_CLASSIFICATION"}),
    #"Added Custom4" = Table.AddColumn(#"Removed Columns","NAME FOR AUTOPILOT", each let 
    currentValue = [#"MANAGING_CORPORATION"] 
in 
    List.First(Table.SelectRows(שמות_חברה, each currentValue <> null and [Column1] <> null and [Column1] <> "" and Text.Contains(Text.From(currentValue), Text.From([Column1])))[Column2], null) ?? currentValue),
    מפתח = Table.AddColumn(#"Added Custom4", "מפתח", each (Text.From([MANAGING_CORPORATION_LEGAL_ID]) ?? "ריק") & "_" & (Text.From([FUND_ID]) ?? "ריק"))
in
    מפתח;

shared Masterlist = let
    Source = Table.NestedJoin(#"פרטי קופות", {"מפתח"}, ALL, {"מפתח"}, "ALL", JoinKind.FullOuter),
    #"Expanded ALL" = Table.ExpandTableColumn(Source, "ALL", {"FUND_ID", "FUND_NAME", "MANAGING_CORPORATION", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID", "חשיפה למניות", "חשיפה למטח", "חשיפה לחול", "סוג קרן", "NAME FOR AUTOPILOT", "מפתח"}, {"FUND_ID", "FUND_NAME", "MANAGING_CORPORATION", "TOTAL_ASSETS", "AVG_ANNUAL_MANAGEMENT_FEE", "AVG_DEPOSIT_FEE", "YEAR_TO_DATE_YIELD", "AVG_ANNUAL_YIELD_TRAILING_3YRS", "AVG_ANNUAL_YIELD_TRAILING_5YRS", "STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID", "חשיפה למניות", "חשיפה למטח", "חשיפה לחול", "סוג קרן", "NAME FOR AUTOPILOT", "מפתח.1"}),
    #"שילוב מפתחות" = Table.AddColumn(#"Expanded ALL", "מפתח_משולב", each if [מפתח] = null then [מפתח.1] else [מפתח]),
    #"Removed Columns2" = Table.RemoveColumns(#"שילוב מפתחות",{"מפתח", "מפתח.1"}),
    #"Renamed Columns4" = Table.RenameColumns(#"Removed Columns2",{{"מפתח_משולב", "מפתח"}}),
    #"מספר מסלול" = Table.AddColumn(#"Renamed Columns4", "מספר מסלול", each if [מספר מסלול השקעה] = null then [FUND_ID] else [מספר מסלול השקעה]),
    #"Removed Columns" = Table.RemoveColumns(#"מספר מסלול",{"מספר מסלול השקעה", "FUND_ID"}),
    #"Added Conditional Column" = Table.AddColumn(#"Removed Columns", "Custom.1", each if [NAME FOR AUTOPILOT] = null then [חברה] else [NAME FOR AUTOPILOT]),
    #"Removed Columns1" = Table.RemoveColumns(#"Added Conditional Column",{"NAME FOR AUTOPILOT", "חברה"}),
    #"Renamed Columns" = Table.RenameColumns(#"Removed Columns1",{{"Custom.1", "חברה"}}),
    #"Added Conditional Column1" = Table.AddColumn(#"Renamed Columns", "שם מסלול", each if [שם מסלול קצר] = null then [FUND_NAME] else [שם מסלול קצר]),
    #"Removed Columns3" = Table.RemoveColumns(#"Added Conditional Column1",{"FUND_NAME", "שם מסלול קצר"}),
    #"Removed Columns4" = Table.RemoveColumns(#"Removed Columns3",{"MANAGING_CORPORATION"}),
    #"Renamed Columns1" = Table.RenameColumns(#"Removed Columns4",{{"YEAR_TO_DATE_YIELD", "מתחילת שנה"}, {"AVG_ANNUAL_YIELD_TRAILING_3YRS", "3 שנה ממוצע"}, {"AVG_ANNUAL_YIELD_TRAILING_5YRS", "5 שנה ממוצע"}}),
    #"Renamed Columns2" = Table.RenameColumns(#"Renamed Columns1",{{"TOTAL_ASSETS", "סך נכסים"}}),
    #"Renamed Columns3" = Table.RenameColumns(#"Renamed Columns2",{{"AVG_DEPOSIT_FEE", "ד""נ הפקדות"}, {"AVG_ANNUAL_MANAGEMENT_FEE", "ד""נ צבירה"}}),
    #"Removed Columns5" = Table.RemoveColumns(#"Renamed Columns3",{"STOCK_MARKET_EXPOSURE", "FOREIGN_EXPOSURE", "FOREIGN_CURRENCY_EXPOSURE", "MANAGING_CORPORATION_LEGAL_ID"}),
    #"Merged Queries" = Table.NestedJoin(#"Removed Columns5", {"מפתח"}, #"איזון אקטוארי שנה", {"מפתח"}, "איזון אקטוארי שנה", JoinKind.LeftOuter),
    #"Expanded איזון אקטוארי שנה" = Table.ExpandTableColumn(#"Merged Queries", "איזון אקטוארי שנה", {"איזון אקטוארי שנה"}, {"איזון אקטוארי"}),
    #"Merged Queries1" = Table.NestedJoin(#"Expanded איזון אקטוארי שנה", {"מפתח"}, #"תשואה שנה אחורה", {"מפתח"}, "תשואה שנה אחורה", JoinKind.LeftOuter),
    #"Expanded תשואה שנה אחורה" = Table.ExpandTableColumn(#"Merged Queries1", "תשואה שנה אחורה", {"תשואה שנה אחורה"}, {"תשואה שנתי"}),
    #"Reordered Columns" = Table.ReorderColumns(#"Expanded תשואה שנה אחורה",{"סוג קרן", "חברה", "מספר מסלול", "סוג מסלול", "מתחילת שנה", "תשואה שנתי", "3 שנה ממוצע", "5 שנה ממוצע", "סך נכסים", "ד""נ הפקדות", "ד""נ צבירה", "איזון אקטוארי", "שם מסלול", "חשיפה למניות", "חשיפה למטח", "חשיפה לחול", "מספר קופה -אישור מס הכנסה", "מפתח"})
in
    #"Reordered Columns";

shared שמות_חברה = let
    Source = Table.FromRows(Json.Document(Binary.Decompress(Binary.FromText("jVZtbtswDL2K0d+bUezPDtP2GLtHHCdzjCiJHQT1x4V4nZGPpKQ4TjugSMn3KImkSFpvby+0oZY6uuG3pQO1Lz/WwI8fsO0oMNDTQa2SCn7HS2TBQL3wuWr8yIuCcioCP+OQSnATC6ppcnJPY6EcJEM70WinhCvgjuxVwAqTzPnAO09sGHgXFho6aRQrOFZsbZdt8nPLfgU9UkXgn1TRRlAVgLVIzaXgf5LHmvefxWQVNwdbsHu6+B24atk7sncWclLAXdms4s3aghlJx87dVBFGIxshZBUspIZGtRTBsJo3xFYN78qHFLxgh2WN2n5lYM52bNQjipOwB3a4U1X9/4JfC6lGMSL2kHOJsSTuUXPiVY9a2sn6K4BWr+BbG7vAhuoCMd2S3yuoeXt+f9HmcRH4UFIo6VoKEWUwMxtOvAHOFpfa5OFTzu7x6tXkovlgZgXN7MFGnVlgqdRKaTL5VS3W3BK3FaO3y5hi1r11d26Wn7KmkszmR6/RmhumOw85KeCmUlox8PXiynNVeQ777M2QFOPkYDnooGxSvbI4Fb36qGKsuE9Wz8aYYr7u5S60Qjae/hXUZ03BOwSbLyov76jhfzcNYAWFtXbXrI02cYzYcQWNcVeYY7PH7ar19cRbH5Dmk/ZxDsBGemuWueSNpgq4ig0HGVwb5BvF/oCZZcvqkX/PqXUewXiT4oRZ5apNklZGmM+uXNWz3v+8vv76Lfng+jCllhoOzuD0/zCzvucLlVq9lTSW1JTa9ksws+VomjQf7hDLqSWn4IKR2XDT5D6gcUoPacNctQraysdOy0bFOMn3tPVZLqLhFaez0Tkrn9BeL/cOR3fI9C6Y5sJHOQe/zjtTadTLwwYNrm3ywr2xesWXDtyAaC2ip9z9ygK11epZK2gcIZfsdLmixXHfmeT7nFm4pXmUIekp4h+swMnv8PCY4+PEucjIYTtO6cx1Nqb5kBlLfx3tgxTb8ilr02VAg8SHQlLB90huqxMuKT75MdlPPt9t7C/A9JUAUtDWmiQ+Dx+J+EQcvD6TYpy8WDbZs0GNgFozl9TjD++MTItjxao03qBPlgccK2rkpZVGn/CaQumvoMv9R057pVVTqZ/PSazdY8fJQ89VGwJtijkpdmGDXfnBLy0HrO07XhK07VUE3tFfNuaL4FczXYVeIP6UhbOB2YO9aRUogHx8/AM=", BinaryEncoding.Base64), Compression.Deflate)), let _t = ((type nullable text) meta [Serialized.Text = true]) in type table [Column1 = _t, Column2 = _t])
in
    Source;

shared סוג_מסלול = let
    Source = Table.FromRows(Json.Document(Binary.Decompress(Binary.FromText("lZJbboMwEEW3YvEdJJL2J2tJs6emgRIUSkNllYYNzXZ6rnHVWPSRfIDMnblnHmazyWy0J+usstYae3EcHjmceUaH5jm8IzaKZovMBj68YnK12XYBorMPO9rzr55UCJYBywkJQ0m1EZuaGJWeCrHCAUPpaK7mENJmWgRf9qd2hBvszUqZflD/s7ncUaBnwspeXdhTa3vBEvUo2xQS0V2OWNseWhzPo/Zk0nlHUoNQzi3gQqm56SsSB/bx7vrJd6bximSvkbTcWn116CfCq6K4F26H4UBePSlXgHaBoF9kuV6vcmx3KUjyzaAi57WcgYoJpF9geOByblum+zb+xbliwwlp+wk=", BinaryEncoding.Base64), Compression.Deflate)), let _t = ((type nullable text) meta [Serialized.Text = true]) in type table [Column1 = _t, Column2 = _t])
in
    Source;

shared fnPeriodShift = (period as number, delta as number) as number =>
let
    y  = Number.IntegerDivide(period, 100),
    m  = Number.Mod(period, 100),
    t  = y * 12 + (m - 1) + delta,
    ny = Number.IntegerDivide(t, 12),
    nm = Number.Mod(t, 12) + 1
in
    ny * 100 + nm;

shared fnNum = (v as any) as nullable number =>
    if v = null or v = "" then null else try Number.From(v) otherwise null;

shared #"תשואה שנה אחורה" = let
    pullWin = (rid as text, legalField as text, threshold as number) as table =>
        let
            limit = 32000,
            getPage = (offset as number) as list =>
                Json.Document(Web.Contents(
                    "https://data.gov.il/api/3/action/datastore_search",
                    [Query = [resource_id = rid, sort = "REPORT_PERIOD desc", limit = Text.From(limit), offset = Text.From(offset)]]
                ))[result][records],
            pages = List.Generate(
                () => [off = 0, recs = getPage(0)],
                each List.Count([recs]) > 0,
                each let minP = List.Min(List.Transform([recs], each fnNum(Record.Field(_, "REPORT_PERIOD")))),
                         stop = List.Count([recs]) < limit or (minP <> null and minP < threshold),
                         nextOff = [off] + limit
                     in  [off = nextOff, recs = if stop then {} else getPage(nextOff)],
                each [recs]),
            tbl   = Table.FromList(List.Combine(pages), Splitter.SplitByNothing(), null, null, ExtraValues.Error),
            exp   = Table.ExpandRecordColumn(tbl, "Column1", {"FUND_ID", legalField, "REPORT_PERIOD", "MONTHLY_YIELD"}, {"FUND_ID","LEGAL_ID","REPORT_PERIOD","VAL"}),
            typed = Table.TransformColumns(exp, {{"REPORT_PERIOD", each fnNum(_), type nullable number},{"VAL", each fnNum(_), type nullable number}}),
            win   = Table.SelectRows(typed, each [REPORT_PERIOD] <> null and [REPORT_PERIOD] >= threshold),
            key   = Table.AddColumn(win, "מפתח", each (Text.From(Record.Field(_, "LEGAL_ID")) ?? "ריק") & "_" & (Text.From([FUND_ID]) ?? "ריק"), type text)
        in
            Table.SelectColumns(key, {"מפתח","REPORT_PERIOD","VAL"}),

    latest    = fnNum(Json.Document(Web.Contents(
                    "https://data.gov.il/api/3/action/datastore_search",
                    [Query = [resource_id = "a30dcbea-a1d2-482c-ae29-8f781f5025fb", sort = "REPORT_PERIOD desc", limit = "1"]]
                ))[result][records]{0}[REPORT_PERIOD]),
    threshold = fnPeriodShift(latest, -13),

    // פנסיה — מתוך פנסיה נט הקיים (בלי משיכה נוספת)
    pen = let
              t = Table.TransformColumns(#"פנסיה נט", {{"REPORT_PERIOD", each fnNum(_), type nullable number},{"MONTHLY_YIELD", each fnNum(_), type nullable number}}),
              w = Table.SelectRows(t, each [REPORT_PERIOD] <> null and [REPORT_PERIOD] >= threshold),
              k = Table.AddColumn(w, "מפתח", each (Text.From([MANAGING_CORPORATION_LEGAL_ID]) ?? "ריק") & "_" & (Text.From([FUND_ID]) ?? "ריק"), type text),
              s = Table.RenameColumns(Table.SelectColumns(k, {"מפתח","REPORT_PERIOD","MONTHLY_YIELD"}), {{"MONTHLY_YIELD","VAL"}})
          in  s,

    gemel = pullWin("a30dcbea-a1d2-482c-ae29-8f781f5025fb", "MANAGING_CORPORATION_LEGAL_ID", threshold),
    insur = pullWin("c6c62cc7-fe02-4b18-8f3e-813abfbb4647", "PARENT_COMPANY_LEGAL_ID",       threshold),
    union = Table.Combine({gemel, insur, pen}),

    chain = (rows as table) as nullable number =>
        let
            td   = Table.Distinct(rows, {"REPORT_PERIOD"}),
            map  = Record.FromList(td[VAL], List.Transform(td[REPORT_PERIOD], each Text.From(_))),
            need = List.Transform({0..11}, each fnPeriodShift(latest, -_)),
            vals = List.Transform(need, each Record.FieldOrDefault(map, Text.From(_), null)),
            res  = if List.Contains(vals, null) then null else (List.Product(List.Transform(vals, each 1 + _ / 100)) - 1) * 100
        in
            res,

    grouped = Table.Group(union, {"מפתח"}, {{"ret", each chain(_), type nullable number}}),
    out     = Table.RenameColumns(grouped, {{"ret", "תשואה שנה אחורה"}}),
    #"Divided Column" = Table.TransformColumns(out, {{"תשואה שנה אחורה", each _ / 100, type number}}),
    #"Changed Type" = Table.TransformColumnTypes(#"Divided Column",{{"תשואה שנה אחורה", Percentage.Type}})
in
    #"Changed Type"
;

shared #"איזון אקטוארי שנה" = let
    Source = #"פנסיה נט",
    act = Table.SelectRows(
              Table.TransformColumns(Source, {{"ACTUARIAL_ADJUSTMENT", each fnNum(_), type nullable number}}),
              each [ACTUARIAL_ADJUSTMENT] <> null and [REPORT_PERIOD] <> null),
    key = Table.AddColumn(act, "מפתח",
              each (Text.From([MANAGING_CORPORATION_LEGAL_ID]) ?? "ריק") & "_" & (Text.From([FUND_ID]) ?? "ריק"),
              type text),
    one = (rows as table) as nullable number =>
        let
            endQ   = List.Max(rows[REPORT_PERIOD]),
            startQ = fnPeriodShift(endQ, -9),
            td     = Table.Distinct(rows, {"REPORT_PERIOD"}),
            map    = Record.FromList(td[ACTUARIAL_ADJUSTMENT], List.Transform(td[REPORT_PERIOD], each Text.From(_))),
            hasStart = Record.FieldOrDefault(map, Text.From(startQ), null) <> null,
            inWin  = List.Select(
                        Table.SelectRows(rows, each [REPORT_PERIOD] >= startQ and [REPORT_PERIOD] <= endQ)[ACTUARIAL_ADJUSTMENT],
                        each _ <> null),
            res    = if (not hasStart) or List.Count(inWin) = 0 then null
                     else (List.Product(List.Transform(inWin, each 1 + _ / 100)) - 1) * 100
        in
            res,
    grouped = Table.Group(key, {"מפתח"}, {{"a1", each one(_), type nullable number}}),
    out = Table.RenameColumns(grouped, {{"a1", "איזון אקטוארי שנה"}}),
    #"Changed Type" = Table.TransformColumnTypes(out,{{"איזון אקטוארי שנה", Percentage.Type}}),
    #"Divided Column" = Table.TransformColumns(#"Changed Type", {{"איזון אקטוארי שנה", each _ / 100, Percentage.Type}})
in
    #"Divided Column";

shared #"נתוני קרנות" = let
    Source = Excel.Workbook(File.Contents("C:\Users\אריה צבי\Desktop\נתוני קרנות אוטומט WIP.xlsm"), null, true),
    FUND_LIST_Table = Source{[Item="FUND_LIST",Kind="Table"]}[Data],
    #"Removed Columns" = Table.RemoveColumns(FUND_LIST_Table,{"ענף", "דמי ניהול", "הצמדה", "REPLICATION", "דמי נאמנות", "סך ד""נ", "ד""נ משתנים", "מעמד מס", "תאריך נכונות", "שיעור הוספה", "שווי נכסי הקרן", "מחיר קניה (ש""ח)", "מחיר פדיון (ש""ח)", "סטיית תקן", "סיווג עמלת הפצה", "פטור לתושבי חוץ", "תשואות מתחילת החודש", "תשואות מתחילת השנה", "תשואות 12 חודשים", "תשואה 12 חדשים", "תשואה ממוצעת שנתיים", "תשואה ממוצעת 10 שנים", "תאריך עדכון", "תשואה ממוצעת 5 שנים", "אגח מדינה", "אגח ממשלה זרה", "אג""ח קונצרני", "אג""ח להמרה", "ני""ע מסחרי", "תעודות חוב", "סך קונצרני", "היתר עסקה", "מניות", "יה""ש", "מו""פ", "חוזים מניות", "החלף מניות", "אופציות", "חוזים מט""ח", "אקדמה מט""ח", "SPOT מט""ח", "סך גידור", "קרנות מחקות", "קרנות אחרות", "ETF מניות", "ETF אגחים", "ETF אחר", "קרן מקבילה", "הערות", "TER", "SwapFee", """נכסים כשרים""", "סה""כ נגזרים", "סה""כ מניות", "נקוב $", "חשיפה"}),
    #"Added Conditional Column" = Table.AddColumn(#"Removed Columns", "Custom", each if [קרן מחקה] = null then "אחר" else [סיווג ראשי]),
    #"Added Conditional Column1" = Table.AddColumn(#"Added Conditional Column", "Custom.1", each if [גלאט הון] <> null then "גלאט הון" else if [עדה חרדית] <> null then "עדה" else if [תשואה כהלכה] <> null then "תשואה כהלכה" else if [הרב דביר] <> null then "הרב דביר" else "אין"),
    #"Merged Columns" = Table.CombineColumns(#"Added Conditional Column1",{"קרן מחקה", "סיווג ראשי"},Combiner.CombineTextByDelimiter(" - ", QuoteStyle.None),"סיווג")
in
    #"Merged Columns";

shared FileList = let
    Source = Folder.Files("C:\Users\אריה צבי\Documents\financial\רשימות נכסים רשות שוק ההון"),
    Visible = Table.SelectRows(Source, each [Attributes]?[Hidden]? <> true),
    WithKey = Table.AddColumn(Visible, "SortKey",
        each 
            let Parts = Text.Split(Text.BeforeDelimiter([Name], "."), "_"),
                Last  = List.Last(Parts)
            in Number.From(Text.End(Last, 2)) * 10 + Number.From(Text.Start(Last, 2))
    ),
    WithCompany = Table.AddColumn(WithKey, "CompanyType",
    each 
        let Parts = Text.Split(Text.BeforeDelimiter([Name], "."), "_")
        in Parts{0} & "_" & Parts{1}   // "570009852_gm"
),

// 2. Group לפי CompanyType במקום Company
Grouped = Table.Group(WithCompany, {"CompanyType"}, {
    {"LatestRow", each 
        let MaxKey = List.Max([SortKey]),
            Filtered = Table.SelectRows(_, each [SortKey] = MaxKey)
        in Table.First(Filtered)
    , type record}
}),
Flattened = Table.FromRecords(Grouped[LatestRow])
in Flattened;

shared #"אגח - היתר עסקה" = let
    Source = Json.Document(Web.Contents("https://revach.pages.dev/data/securities/bonds_heter.json")),
    Rows   = Source[rows],
    Table  = Table.FromRecords(Rows)
in
    Table;

shared #"הגדרות" = // הגדרות
[
    // קובץ הכשרות (גליון "כשרות"). נקרא בגרסה השמורה האחרונה - לשמור את הקובץ אחרי עדכון הרשימות.
    #"קובץ כשרות" = "C:\Users\אריה צבי\Documents\financial\autopilot\AUTOPILOT.xlsm"
];

shared #"fnמקור_גליונות" = // fnמקור_גליונות(cats) - גליונות המידע מהדוחות שב-FileList, אחרי נרמול, רק מהקטגוריות שב-cats
// (null = כל הגליונות). נפתחים ומעובדים רק הגליונות המבוקשים: כל שאילתה שמשתמשת בפונקציה עם הקטגוריות
// שלה, ולא בכל הגליונות של כל הדוחות. אחרת Refresh All מריץ את כל הנתונים פעם לכל שאילתה, במקביל, והזיכרון נגמר.
// מקור_גליונות - כל גליונות המידע מכל הדוחות ב-FileList, אחרי נרמול שמות גליונות ועמודות.
// פלט (כמו בגרסה הקודמת, כך שהשאילתות הקיימות ממשיכות לעבוד): Category, LegalId, מידע, Clean.
// Clean = טבלה נקייה של הגליון, עם מפתח (LegalId_מספר מסלול), סטטוס, וסוג דוח.
//
// הנרמול נבנה מסריקה של כל 1,055 הדוחות בריפו (AUTOPILOT/סריקה):
//   גליונות: רווחים, סיומת מספרית ("איגרות חוב2"), ושמות חלופיים ("מניות, מב""כ ויה""ש" וכו').
//   עמודות: רווחים/שבירת שורה, סוגריים הפוכים, "(רגל 1)" שנכתב "1 ... (רגל)", כתיב שונה,
//           ו-(בש"ח) בתבנית הישנה -> (באלפי ש"ח). עמודות כפולות מקבלות סיומת (2).
(cats as nullable list) as table =>
let
    TargetSheets = {
        "מזומנים ושווי מזומנים", "פיקדונות מעל 3 חודשים",
        "איגרות חוב", "איגרות חוב ממשלתיות", "ניירות ערך מסחריים",
        "מניות מבכ ויהש", "קרנות סל", "קרנות נאמנות", "קרנות השקעה",
        "כתבי אופציה", "אופציות", "חוזים עתידיים", "מוצרים מובנים",
        "הלוואות", "אפיק השקעה מובטח תשואה", "זכויות מקרקעין",
        "השקעה בחברות מוחזקות", "נכסים אחרים", "מסגרות אשראי",
        "יתרות התחייבות להשקעה",
        "לא סחיר איגרות חוב ממשלתיות", "לא סחיר איגרות חוב מיועדות",
        "לא סחיר ניירות ערך מסחריים", "לא סחיר איגרות חוב",
        "לא סחיר מניות מבכ ויהש", "לא סחיר כתבי אופציה",
        "לא סחיר אופציות", "לא סחיר נגזרים אחרים", "לא סחיר מוצרים מובנים"
    },
    SheetMap = {
        {"מניות, מב""כ ויה""ש",                 "מניות מבכ ויהש"},
        {"לא סחיר מניות, מב""כ ויה""ש",         "לא סחיר מניות מבכ ויהש"},
        {"מניות, מניות בכורה ויחידות השתת",    "מניות מבכ ויהש"},
        {"לא סחיר מניות, מניות בכורה ויחי",    "לא סחיר מניות מבכ ויהש"},
        {"יתרות התחייבויות להשקעה",            "יתרות התחייבות להשקעה"},
        {"יתרת התחייבות להשקעה",               "יתרות התחייבות להשקעה"},
        {"יתרות התחייבות להשקעה (2)",          "יתרות התחייבות להשקעה"},
        {"לא סחיר אגרות חוב ממשלתיות",         "לא סחיר איגרות חוב ממשלתיות"},
        {"לא סחיר אגרות חוב מיועדות",          "לא סחיר איגרות חוב מיועדות"},
        {"פקדונות מעל 3 חודשים",               "פיקדונות מעל 3 חודשים"}
    },
    ColMap = {
        {"בעל ענין/צד קשור",                              "בעל עניין/צד קשור"},
        {"מספר קופה/קרן/ח.פ.. עבור חברת ביטוח",           "מספר קופה/קרן/ח.פ. עבור חברת ביטוח"},
        {"מספר קופה/קרן/.ח.פ עבור חברת ביטוח",            "מספר קופה/קרן/ח.פ. עבור חברת ביטוח"},
        {"קרן/ח.פ. עבור חברת ביטוח/",                     "מספר קופה/קרן/ח.פ. עבור חברת ביטוח"},
        {"מספר מסלול/קרן/קופה",                           "מספר מסלול"},
        {"שווי הוגן (באלפי בש""ח)",                       "שווי הוגן (באלפי ש""ח)"},
        {"שווי הוגן (אלפי בש""ח)",                        "שווי הוגן (באלפי ש""ח)"},
        {"NAV",                                           "NAV (במטבע הדיווח של קרן ההשקעה)"},
        {"NAV(במטבע הדיווח של קרן ההשקעה)",               "NAV (במטבע הדיווח של קרן ההשקעה)"},
        {"נכס בסיס(כתב אופציה)",                          "נכס בסיס (כתב אופציה)"},
        {"מספר מזהה מנפיק",                               "מספר מנפיק"},
        {"שווי הנכסים באפיק",                             "שווי הנכסים באפיק (באלפי ש""ח)"},
        {"מטבע הפעילות",                                  "מטבע פעילות"},
        {"שם קרן ההשקעה",                                 "שם קרן השקעה"},
        {"תאריך העמדת מחויבות לקרן השקעה",                "תאריך העמדת התחייבות לקרן השקעה"},
        {"שם נכס",                                        "שם הנכס האחר"},
        {"פטקור מוביל",                                   "פקטור מוביל"},
        {"פטקור נוסף",                                    "פקטור נוסף"},
        {"Reset תדירות",                                  "תדירות Reset"},
        {"Counterparty - צד נגדי",                        "צד נגדי - Counterparty"},
        {"CSA - נספח התחשבנות בטחונות",                   "נספח התחשבנות בטחונות - CSA"},
        {"שיעור מנכסי ההשקעה (רגל 2)",                    "שיעור מנכסי אפיק ההשקעה (רגל 2)"},
        {"שיעור מסך אפיק ההשקעה (רגל 2)",                 "שיעור מסך נכסי ההשקעה (רגל 2)"},
        {"שער חליפין2",                                   "שער חליפין (רגל 2)"}
    },
    PctCol   = "שיעור מסך נכסי ההשקעה",
    Digits   = {"0".."9"},
    Bidi     = List.Transform({8206, 8207, 8234, 8235, 8236, 8237, 8238, 8294, 8295, 8296, 8297}, Character.FromNumber),
    WS       = {" ", Character.FromNumber(160), "#(cr)", "#(lf)", "#(tab)"},

    Lookup   = (map as list, k as text) as text =>
                   let hit = List.Select(map, each _{0} = k) in if List.IsEmpty(hit) then k else hit{0}{1},
    Squeeze  = (t as text) as text => Text.Combine(List.Select(Text.SplitAny(t, Text.Combine(WS)), each _ <> ""), " "),
    AsText   = (v as any) as text => if v = null then "" else (try Text.From(v) otherwise ""),

    CanonSheet = (name as text) as text =>
        let
            n1 = Lookup(SheetMap, Squeeze(name)),
            n2 = if List.Contains(TargetSheets, n1) then n1 else Text.Trim(Text.TrimEnd(n1, Digits))
        in
            Lookup(SheetMap, n2),

    NormCol = (h as any) as text =>
        let
            t1 = Squeeze(Text.Remove(AsText(h), Bidi)),
            // סוגריים הפוכים: "(ערך נקוב (יחידות" -> "ערך נקוב (יחידות)", "(1 X (רגל" -> "X (רגל 1)"
            opens  = List.Count(Text.PositionOf(t1, "(", Occurrence.All)),
            closes = List.Count(Text.PositionOf(t1, ")", Occurrence.All)),
            t2 = if Text.StartsWith(t1, "(") and opens > closes then
                     let
                         rest = Text.Trim(Text.Range(t1, 1)),
                         lead = Text.Combine(List.FirstN(Text.ToList(rest), each List.Contains(Digits, _))),
                         body = Text.Trim(Text.Range(rest, Text.Length(lead)))
                     in
                         body & (if lead = "" then "" else " " & lead) & ")"
                 else t1,
            // "1 מספר עסקה (רגל)" -> "מספר עסקה (רגל 1)"
            tok = Text.Split(t2, " "),
            t3 = if Text.EndsWith(t2, " (רגל)") and List.Count(tok) > 2 and tok{0} <> "" and Text.Select(tok{0}, Digits) = tok{0}
                 then Text.Combine(List.RemoveLastN(List.Skip(tok, 1), 1), " ") & " (רגל " & tok{0} & ")"
                 else t2,
            t4 = Text.Replace(Text.Replace(t3, "(בש""ח)", "(באלפי ש""ח)"), "(נטו בש""ח)", "(נטו באלפי ש""ח)")
        in
            Lookup(ColMap, t4),

    IsJunk = (n as text) as logical =>
        n = "" or Text.StartsWith(n, "עמודה") or Text.StartsWith(n, "Column")
        or List.Contains({"capsule", "None", "תא ללא תוכן, המשך בתא הבא"}, n)
        or Text.StartsWith(n, "סוף מידע") or Text.StartsWith(n, "סוף צידי") or Text.StartsWith(n, "תחילת מידע")
        or Text.Contains(n, "הגעת לשדה האחרון"),

    // ערכי מילוי של תבנית הדיווח (נמצאו בסריקת כל הקבצים) - מוחלפים ב-null בכל תא
    PlaceholderExact = {"ריק במקור", "תא ללא תוכן, המשך בתא הבא", "הגעת לשדה האחרון בשורה זו",
                        "שורה זו ריקה", "סוף מידע", "סוף טבלה", "סוף מידע טבלה", "--סוף גליון--"},
    PlaceholderPrefix = {"סוף מידע", "סוף טבלה", "סוף צידי", "תחילת מידע", "--סוף", "הגעת לשדה האחרון"},
    IsPlaceholderText = (t as text) as logical =>
        let x = Text.Trim(t) in
        List.Contains(PlaceholderExact, x) or List.AnyTrue(List.Transform(PlaceholderPrefix, each Text.StartsWith(x, _))),
    CleanCell = (v as any) as any => if v is text and IsPlaceholderText(v) then null else v,
    IsEmpty = (v as any) as logical => v = null or (v is text and Text.Trim(v) = ""),

    ErrRow = (legalId as text, reason as text) as table =>
        #table(type table [מפתח = text, #"סטטוס" = text, #"סיבה" = text], {{legalId & "_שגיאה", "שגיאה", reason}}),

    // ── נרמול גליון: Data גולמי -> טבלה נקייה עם מפתח ──
    Norm = (data0 as table, legalId as text, reportType as text) as table =>
        let
            // כמו במקור: רק 63 העמודות הראשונות (יש קבצים עם אלפי עמודות ריקות; הטבלה הרחבה ביותר מסתיימת בעמודה 54)
            data63 = Table.SelectColumns(data0, List.FirstN(Table.ColumnNames(data0), 63)),
            // תאי שגיאה בקובץ המקור (#N/A, #VALUE! ...) -> ריק, אחרת כל השאילתה נכשלת ב-DataFormat.Error
            noErr  = Table.ReplaceErrorValues(data63, List.Transform(Table.ColumnNames(data63), each {_, null})),
            // שורות ריקות אחרי סוף הנתונים לא נכנסות (סינון מספר מסלול למטה), עמודות - תקרת 63 וחיתוך
            // בעמודת האחוז. הגודל המוצהר בקובץ לא נקרא (InferSheetDimensions). אין צורך לחצוץ את כל הגליון לזיכרון.
            data   = noErr,
            cols0  = Table.ColumnNames(data),
            // תחילת הטבלה לא תמיד ב-A1. כמו במקור: חיפוש רק ב-15 השורות וב-6 העמודות הראשונות
            // (בכל הדוחות הכותרת מגיעה לכל היותר לשורה 10, עמודה C).
            scanN  = List.Min({6, List.Count(cols0)}),
            top    = Table.FirstN(data, 15),
            scan   = Table.ToRows(Table.SelectColumns(top, List.FirstN(cols0, scanN))),
            byTrack = List.PositionOf(
                         List.Transform(scan, (r) => List.AnyTrue(List.Transform(r, each Text.Contains(AsText(_), "מספר מסלול")))),
                         true),
            // גיבוי: קבצים שבהם כותרות שתי העמודות הראשונות ריקות (למשל 570005850) -
            // מזהים את שורת הכותרות לפי "שיעור מסך נכסי ההשקעה" (העמודה האחרונה בכל טבלה)
            byPct  = List.PositionOf(
                         List.Transform(Table.ToRows(top), (r) => List.Contains(List.Transform(r, NormCol), PctCol)),
                         true),
            hdrIdx = if byTrack <> -1 then byTrack else byPct,
            out =
                if hdrIdx = -1 then ErrRow(legalId, "לא נמצאה שורת כותרות")
                else
                let
                    namesA  = List.Transform(Record.FieldValues(Table.Skip(data, hdrIdx){0}), NormCol),
                    lead    = List.Count(List.FirstN(namesA, each _ = "")),
                    names0  = if byTrack = -1 and lead >= 2
                              then List.FirstN(namesA, lead - 2)
                                   & {"מספר קופה/קרן/ח.פ. עבור חברת ביטוח", "מספר מסלול"}
                                   & List.Skip(namesA, lead)
                              else namesA,
                    // חיתוך אחרי העמודה האחרונה של הטבלה (ההופעה הראשונה של "שיעור מסך נכסי ההשקעה")
                    pctPos  = List.PositionOf(names0, PctCol),
                    lastIdx = if pctPos = -1 then List.Count(names0) - 1 else pctPos,
                    idx     = List.Select({0..lastIdx}, each not IsJunk(names0{_})),
                    picked  = List.Transform(idx, each names0{_}),
                    dedup   = List.Accumulate(List.Positions(picked), {}, (acc, i) =>
                                  let
                                      n = picked{i},
                                      k = List.Count(List.Select(List.FirstN(picked, i), each _ = n))
                                  in
                                      acc & {if k = 0 then n
                                             else if n = "שער חליפין" then "שער חליפין (רגל 2)"
                                             else n & " (" & Text.From(k + 1) & ")"}),
                    final   = if List.Contains(dedup, "שער חליפין (רגל 2)")
                              then List.ReplaceValue(dedup, "שער חליפין", "שער חליפין (רגל 1)", Replacer.ReplaceValue)
                              else dedup,
                    srcCols = List.Transform(idx, each cols0{_}),
                    body    = Table.SelectColumns(Table.Skip(data, hdrIdx + 1), srcCols),
                    renamed = Table.RenameColumns(body, List.Zip({srcCols, final})),
                    res =
                        if not List.Contains(final, "מספר מסלול") then ErrRow(legalId, "אין עמודת 'מספר מסלול' אחרי נרמול")
                        else
                        let
                            cleaned  = Table.TransformColumns(renamed, List.Transform(final, each {_, CleanCell})),
                            descCols = List.RemoveItems(final, {"מספר קופה/קרן/ח.פ. עבור חברת ביטוח", "מספר מסלול", PctCol}),
                            f1 = Table.SelectRows(cleaned, each not IsEmpty([מספר מסלול])),
                            // כל שורה עם מספר מסלול ופרט כלשהו נכללת - גם בלי שיעור מנכסי ההשקעה (כל פיסת מידע נכנסת)
                            f2 = f1,
                            // שורה בלי שום פרט מלבד מספר מסלול/אחוז (למשל "ריק במקור" בכל התאים) - לא נכללת
                            f3 = if List.IsEmpty(descCols) then f2 else Table.SelectRows(f2, (r) => List.AnyTrue(List.Transform(descCols, (c) => not IsEmpty(Record.Field(r, c))))),
                            keyed  = Table.AddColumn(f3, "מפתח", each legalId & "_" & AsText([מספר מסלול]), type text),
                            status = Table.AddColumn(keyed, "סטטוס", each "מידע", type text)
                        in
                            Table.AddColumn(status, "סוג דוח", each reportType, type text)
                in
                    res
        in
            out,

    // ── פתיחת כל קובץ פעם אחת, סינון לרשימה הלבנה, נרמול ──
    Wanted = if cats = null then TargetSheets else List.Intersect({TargetSheets, cats}),
    Files = Table.SelectRows(FileList, each [Attributes]?[Hidden]? <> true),
    Open  = Table.AddColumn(Files, "Sheets", (f) =>
        let
            parts = Text.Split(Text.BeforeDelimiter(f[Name], "."), "_"),
            lid   = parts{0},
            rtype = Record.FieldOrDefault([gm = "גמל", pn = "פנסיה", #"in" = "ביטוח", ca = "הבטחת תשואה"], parts{1}, parts{1}),
            // InferSheetDimensions: גודל הגליון לפי התאים בפועל ולא לפי ה-dimension שבקובץ
            // כמו במקור: הקובץ נקרא פעם אחת (Binary.Buffer) ולא מחדש לכל גליון
            wb    = Excel.Workbook(Binary.Buffer(f[Content]), [DelayTypes = true, InferSheetDimensions = true]),
            sh    = Table.SelectRows(wb, each [Kind] = "Sheet"),
            withC = Table.AddColumn(sh, "Category", each CanonSheet([Name]), type text),
            keep  = Table.SelectRows(withC, each List.Contains(Wanted, [Category])),
            recs  = List.Transform(Table.ToRecords(keep), (s) =>
                let
                    a      = try Norm(s[Data], lid, rtype),
                    tbl    = if a[HasError] then ErrRow(lid, "שגיאה: " & a[Error][Message]) else a[Value],
                    status = if List.Contains(Table.ColumnNames(tbl), "סיבה") then "שגיאה" else "מידע"
                in
                    [Category = s[Category], LegalId = lid, #"מידע" = status, Clean = tbl])
        in
            Table.FromRecords(recs, type table [Category = text, LegalId = text, #"מידע" = text, Clean = table])),
    Combined = Table.Combine(Open[Sheets])
in
    Combined;

shared #"fnחיתוך_ריקים" = // fnחיתוך_ריקים - מסיר שורות ועמודות ריקות שאחרי סוף הנתונים בגליון (או CSV).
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
    out;

shared #"עדה - גיליון" = // עדה - מסלולים ברשימת העדה, מהגיליון של העדה ב-Google Sheets (השאילתה ששלחת; נוסף רק חיתוך שורות/עמודות ריקות בסוף).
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
    Valid;

shared #"גליון כשרות" = // גליון כשרות - גליון "כשרות" מקובץ הכשרות (הגדרות[קובץ כשרות]), נקרא פעם אחת לכל העמודות.
// הקובץ נקרא בגרסה השמורה האחרונה שלו. שורות/עמודות ריקות בסוף נחתכות.
let
    Book  = Excel.Workbook(File.Contents(הגדרות[#"קובץ כשרות"]), [DelayTypes = true, InferSheetDimensions = true]),
    Sheet = fnחיתוך_ריקים(Book{[Item = "כשרות", Kind = "Sheet"]}[Data])
in
    Table.Buffer(Sheet);

shared #"fnעמודת_כשרות" = // fnעמודת_כשרות - רשימת המספרים בעמודה אחת בגליון "כשרות" בקובץ הכשרות המקומי (הגדרות[קובץ כשרות]).
// כל עמודה בגליון היא רשימה עצמאית; הכותרת ושורות ריקות מסוננות (נשארים רק תאים שהם מספר שלם).
// הצבעים בגליון לא נקראים. הקובץ נקרא בגרסה השמורה האחרונה שלו.
(letter as text) as list =>
let
    Sheet  = #"גליון כשרות",
    Cols   = Table.ColumnNames(Sheet),
    Idx    = Character.ToNumber(Text.Upper(letter)) - 65,
    Values = if Idx < List.Count(Cols) then Table.Column(Sheet, Cols{Idx}) else {},
    AsKey  = (v as any) as nullable text =>
                 let t = if v = null then "" else Text.Trim(Text.From(v))
                 in if t <> "" and Text.Select(t, {"0".."9"}) = t then Text.From(Number.From(t)) else null
in
    // תא שגיאה (#N/A וכו') נחשב ריק
    List.Buffer(List.Distinct(List.RemoveNulls(List.Transform(Values, each try AsKey(_) otherwise null))));

shared #"כשרות מסלולים" = // כשרות מסלולים: גליון "כשרות" בקובץ הכשרות (הגדרות[קובץ כשרות]) + העדה מהגיליון של העדה.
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
    Table.Sort(T, {{"מספר מסלול", Order.Ascending}});

shared #"קרנות בפיקוח הרב דביר" = // קרנות בפיקוח הרב דביר - עמודה I ("ראד קרנות") בגליון "כשרות" בקובץ הכשרות המקומי.
let
    Nums = fnעמודת_כשרות("I")
in
    #table(type table [#"מספר קרן" = text], List.Transform(Nums, each {_}));

shared #"רשימת הרב לוין" = // רשימת אג"ח לפי היתר עסקה (הרב לוין) ופתרונות - מהאתר. השאילתה ששלחת, עם שני שינויים:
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
    Typed;

shared #"fnבנה_גליון" = // fnבנה_גליון - בונה גליון פלט אחד מכל הדוחות: כל העמודות מהקבצים, ובנוסף:
//   חברה, סוג דוח, סוג קרן, שם מסלול, סוג מסלול (מנורמל, מ-Masterlist), גליון מקור,
//   כשרות המסלול (עמודה לכל כשרות, מהשאילתה "כשרות מסלולים").
// kind:
//   "רגיל"         - בלי תוספות.
//   "קרנות"        - כשרות הקרן לכל שורה (מנתוני קרנות): עמודה לכל כשרות, ו"בפיקוח הרב דביר" (מקובץ הכשרות).
//   "אגח קונצרני"  - סחירות, סוג נייר, ורשימת הרב לוין / עדה / פתרון.
//   "אגח ממשלתי"   - סחירות, סדרה (שחר/גליל/גילון/מק"מ/מט"ח/ערד...), ורשימת הרב לוין / עדה / פתרון.
(cats as list, optional kind as nullable text) as table =>
let
    K = kind ?? "רגיל",
    WS = {" ", Character.FromNumber(160), "#(tab)"},
    Digits = {"0".."9"},
    AsText = (v as any) as text => if v = null then "" else (try Text.From(v) otherwise ""),
    AllDigits = (t as text) as logical => t <> "" and Text.Select(t, Digits) = t,

    // ── 1. איחוד הגליונות ──
    Src    = fnמקור_גליונות(cats),
    Good   = Table.SelectRows(Src, each [#"מידע"] = "מידע"),
    Tables = List.Transform(Table.ToRecords(Good), (r) =>
                 Table.AddColumn(Table.AddColumn(r[Clean], "גליון מקור", each r[Category], type text),
                                 "LegalId", each r[LegalId], type text)),
    Combined = if List.IsEmpty(Tables) then #table({"מפתח", "LegalId", "גליון מקור"}, {}) else Table.Combine(Tables),
    NoStatus = Table.RemoveColumns(Combined, {"סטטוס"}, MissingField.Ignore),

    // ── 2. פרטי מסלול מ-Masterlist (הטבלה בגליון Masterlist) ──
    // תאי שגיאה (#N/A וכו') בטבלאות המקור -> ריק. בלי זה Table.Buffer נכשל והטבלה כולה מוחלפת בריקה.
    NoErr  = (tbl as table) as table => Table.ReplaceErrorValues(tbl, List.Transform(Table.ColumnNames(tbl), each {_, null})),
    ML     = try Table.Buffer(NoErr(Excel.CurrentWorkbook(){[Name = "Masterlist"]}[Content]))
             otherwise #table({"מפתח", "סוג קרן", "חברה", "סוג מסלול", "שם מסלול"}, {}),
    MLsel  = Table.Distinct(Table.SelectColumns(ML, {"מפתח", "סוג קרן", "חברה", "סוג מסלול", "שם מסלול"}, MissingField.UseNull), {"מפתח"}),
    ByLid  = Table.Distinct(
                 Table.SelectRows(
                     Table.AddColumn(Table.SelectColumns(MLsel, {"מפתח", "חברה"}), "LegalId", each Text.BeforeDelimiter(AsText([מפתח]), "_"), type text),
                     each [חברה] <> null),
                 {"LegalId"}),
    J1 = Table.ExpandTableColumn(Table.NestedJoin(NoStatus, {"מפתח"}, MLsel, {"מפתח"}, "ML", JoinKind.LeftOuter),
                                 "ML", {"סוג קרן", "חברה", "סוג מסלול", "שם מסלול"}),
    J2 = Table.ExpandTableColumn(Table.NestedJoin(J1, {"LegalId"}, Table.SelectColumns(ByLid, {"LegalId", "חברה"}), {"LegalId"}, "C", JoinKind.LeftOuter),
                                 "C", {"חברה"}, {"חברה (לפי ח.פ.)"}),
    J3 = Table.RemoveColumns(
             Table.AddColumn(J2, "חברה_", each [חברה] ?? [#"חברה (לפי ח.פ.)"], type text),
             {"חברה", "חברה (לפי ח.פ.)"}),
    J4 = Table.RenameColumns(J3, {{"חברה_", "חברה"}}),

    // ── 3. כשרות המסלול (מהשאילתה "כשרות מסלולים": קובץ הכשרות + גיליון העדה), לפי מספר מסלול ──
    KR     = try Table.Buffer(NoErr(#"כשרות מסלולים")) otherwise #table({"מספר מסלול"}, {}),
    KCols0 = List.RemoveItems(Table.ColumnNames(KR), {"מספר מסלול"}),
    KCols  = List.Transform(KCols0, each "מסלול - " & _),
    KT     = Table.RenameColumns(KR, List.Zip({KCols0, KCols})),
    J4b    = Table.AddColumn(J4, "_trk", each AsText([מספר מסלול]), type text),
    J5     = Table.RemoveColumns(
                 Table.ExpandTableColumn(Table.NestedJoin(J4b, {"_trk"}, KT, {"מספר מסלול"}, "K", JoinKind.LeftOuter), "K", KCols),
                 {"_trk"}),

    // ── 4. תוספות לפי סוג הגליון ──
    SecKey = (v as any) as record =>
        let
            raw  = Text.Upper(Text.Remove(AsText(v), WS)),
            isIL = Text.StartsWith(raw, "IL") and Text.Length(raw) = 12 and AllDigits(Text.Middle(raw, 2)),
            num  = if isIL then Number.From(Text.Middle(raw, 2, 9))
                   else if AllDigits(raw) and Text.Length(raw) <= 9 then Number.From(raw)
                   else null
        in
            [Raw = raw, Num = num, IsIsin = isIL or (Text.Length(raw) = 12 and not AllDigits(Text.Start(raw, 2)))],

    // קרנות: נתוני קרנות לפי מספר קרן (7 ספרות) או ISIN
    FundCols = {"כשר", "גלאט הון", "עדה חרדית", "תשואה כהלכה", "הרב דביר"},
    AddFunds = (t as table) as table =>
        let
            FR      = try Table.Buffer(NoErr(#"נתוני קרנות")) otherwise #table({"מספר קרן", "ISIN"} & FundCols, {}),
            FRsel   = Table.SelectColumns(FR, {"מספר קרן", "ISIN"} & FundCols, MissingField.UseNull),
            ByNum   = Table.Distinct(Table.SelectRows(
                          Table.AddColumn(FRsel, "k", each try Text.From(Int64.From([מספר קרן])) otherwise null, type text),
                          each [k] <> null), {"k"}),
            ByIsin  = Table.Distinct(Table.SelectRows(
                          Table.AddColumn(FRsel, "k", each if [ISIN] = null then null else Text.Upper(Text.Remove(Text.From([ISIN]), WS)), type text),
                          each [k] <> null and [k] <> ""), {"k"}),
            NumMap  = Record.FromList(List.Transform(Table.ToRecords(ByNum), each Record.SelectFields(_, FundCols)), ByNum[k]),
            IsinMap = Record.FromList(List.Transform(Table.ToRecords(ByIsin), each Record.SelectFields(_, FundCols)), ByIsin[k]),
            Empty   = Record.FromList(List.Repeat({null}, List.Count(FundCols)), FundCols),
            WithRec = Table.AddColumn(t, "_F", each
                          let
                              k   = SecKey(Record.FieldOrDefault(_, "מספר נייר ערך", null)),
                              // בקרנות ישראליות: 7 הספרות של מספר הקרן (בלי 00 וספרת הביקורת)
                              num = if k[Num] = null then null else Text.From(Number.Mod(k[Num], 10000000)),
                              hit = (if num = null then null else Record.FieldOrDefault(NumMap, num, null))
                                    ?? Record.FieldOrDefault(IsinMap, k[Raw], null)
                          in
                              hit ?? Empty),
            Exp     = Table.ExpandRecordColumn(WithRec, "_F", FundCols, List.Transform(FundCols, each "קרן - " & _)),
            // קרנות בפיקוח הרב דביר (עמודה I בגליון "כשרות"), לפי 7 הספרות של מספר הקרן
            Dvir    = try List.Buffer(#"קרנות בפיקוח הרב דביר"[#"מספר קרן"]) otherwise {},
            WithDvir = Table.AddColumn(Exp, "קרן - בפיקוח הרב דביר", each
                          let k = SecKey(Record.FieldOrDefault(_, "מספר נייר ערך", null)),
                              num = if k[Num] = null then null else Text.From(Number.Mod(k[Num], 10000000))
                          in if num <> null and List.Contains(Dvir, num) then "כן" else null, type nullable text)
        in
            WithDvir,

    // אג"ח: רשימת הרב לוין (מספר ניי"ע / ISIN) + עדה (מהאתר, ואם אין - מ-bonds_heter.json)
    AddBonds = (t as table) as table =>
        let
            LV      = try Table.Buffer(NoErr(#"רשימת הרב לוין")) otherwise
                          #table({"מספר ניי""ע", "isin", "אישור ת""ע", "קיים פתרון", "פירוט פתרון", "עדה (אתר)"}, {}),
            LVCols  = {"אישור ת""ע", "קיים פתרון", "פירוט פתרון", "עדה (אתר)"},
            LVnum   = Table.Distinct(Table.SelectRows(Table.AddColumn(LV, "k", each AsText([#"מספר ניי""ע"]), type text), each [k] <> ""), {"k"}),
            LVisin  = Table.Distinct(Table.SelectRows(Table.AddColumn(LV, "k", each Text.Upper(AsText([isin])), type text), each [k] <> ""), {"k"}),
            LVNumMap  = Record.FromList(List.Transform(Table.ToRecords(LVnum),  each Record.SelectFields(_, LVCols, MissingField.UseNull)), LVnum[k]),
            LVIsinMap = Record.FromList(List.Transform(Table.ToRecords(LVisin), each Record.SelectFields(_, LVCols, MissingField.UseNull)), LVisin[k]),

            BH      = try Table.Buffer(NoErr(#"אגח - היתר עסקה")) otherwise #table({"isin", "ada_status"}, {}),
            BHisin  = Table.Distinct(Table.SelectRows(Table.AddColumn(BH, "k", each Text.Upper(AsText(Record.FieldOrDefault(_, "isin", null))), type text), each [k] <> ""), {"k"}),
            AdaMap  = Record.FromList(List.Transform(Table.ToRecords(BHisin), each Record.FieldOrDefault(_, "ada_status", null)), BHisin[k]),

            WithRec = Table.AddColumn(t, "_B", each
                          let
                              k   = SecKey(Record.FieldOrDefault(_, "מספר נייר ערך", null)),
                              lv  = (if k[IsIsin] then Record.FieldOrDefault(LVIsinMap, k[Raw], null) else null)
                                    ?? (if k[Num] = null then null else Record.FieldOrDefault(LVNumMap, Text.From(k[Num]), null)),
                              ada = (if lv = null then null else lv[#"עדה (אתר)"])
                                    ?? (if k[IsIsin] then Record.FieldOrDefault(AdaMap, k[Raw], null) else null)
                          in
                              [#"היתר עסקה - הרב לוין" = if lv = null then null else lv[#"אישור ת""ע"],
                               #"רשימת העדה"           = ada,
                               #"קיים פתרון"           = if lv = null then null else lv[#"קיים פתרון"],
                               #"פירוט פתרון"          = if lv = null then null else lv[#"פירוט פתרון"]]),
            Exp     = Table.ExpandRecordColumn(WithRec, "_B", {"היתר עסקה - הרב לוין", "רשימת העדה", "קיים פתרון", "פירוט פתרון"})
        in
            Exp,

    Tradability = (t as table) as table =>
        Table.AddColumn(t, "סחירות", each if Text.StartsWith([גליון מקור], "לא סחיר") then "לא סחיר" else "סחיר", type text),

    GovSeries = (r as record) as text =>
        let
            cat  = r[גליון מקור],
            m    = Text.Trim(AsText(Record.FieldOrDefault(r, "מאפיין עיקרי", null))),
            n    = AsText(Record.FieldOrDefault(r, "שם נייר ערך", null)),
            iss  = AsText(Record.FieldOrDefault(r, "שם מנפיק", null)),
            isIL = Text.Contains(n & " " & iss, "ישראל") or Text.Contains(Text.Upper(n & " " & iss), "ISRAEL")
        in
            if cat = "לא סחיר איגרות חוב מיועדות" then
                (if Text.Contains(m, "ערד") then "ערד" else if m = "" then "מיועדות - אחר" else m)
            else if Text.Contains(m, "מק""מ") or Text.Contains(n, "מ.ק.מ") or Text.Contains(n, "מק""מ") or Text.Contains(n, "מקמ") or Text.Contains(n, "מלווה קצר") then "מק""מ"
            else if Text.Contains(m, "ריבית משתנה") or Text.Contains(n, "משתנה") then "גילון (ריבית משתנה)"
            else if Text.StartsWith(m, "צמוד למדד") or (Text.Contains(n, "צמוד") and not Text.Contains(n, "מט")) then "גליל (צמוד מדד)"
            else if Text.StartsWith(m, "לא צמוד") or Text.Contains(n, "שקל") then "שחר (שקלי קבוע)"
            else if Text.Contains(m, "מט""ח") then (if isIL then "ממשלת ישראל - מט""ח" else "ממשלה זרה")
            else "אחר",

    Extra =
        if K = "קרנות" then AddFunds(J5)
        else if K = "אגח קונצרני" then
            AddBonds(Table.AddColumn(Tradability(J5), "סוג נייר", each
                if Text.Contains([גליון מקור], "ניירות ערך מסחריים") then "ני""ע מסחרי" else "אג""ח", type text))
        else if K = "אגח ממשלתי" then
            AddBonds(Table.AddColumn(Tradability(J5), "סדרה", each GovSeries(_), type text))
        else J5,

    // ── 5. סדר עמודות: פרטי מסלול וכשרות קודם, אחר כך כל עמודות הקובץ ──
    Front = {"חברה", "סוג דוח", "סוג קרן", "מספר מסלול", "שם מסלול", "סוג מסלול", "מפתח", "גליון מקור",
             "סחירות", "סוג נייר", "סדרה"} & KCols,
    NoLid  = Table.RemoveColumns(Extra, {"LegalId"}, MissingField.Ignore),
    Result = Table.ReorderColumns(NoLid,
                 List.Select(Front, each List.Contains(Table.ColumnNames(NoLid), _))
                 & List.Select(Table.ColumnNames(NoLid), each not List.Contains(Front, _)))
in
    Result;

shared #"מזומנים ושווי מזומנים" = fnבנה_גליון({"מזומנים ושווי מזומנים"}, null);

shared #"פיקדונות מעל 3 חודשים" = fnבנה_גליון({"פיקדונות מעל 3 חודשים"}, null);

shared #"אגח קונצרני - פירוט" = fnבנה_גליון({"איגרות חוב", "ניירות ערך מסחריים", "לא סחיר איגרות חוב", "לא סחיר ניירות ערך מסחריים"}, "אגח קונצרני");

shared #"אגח ממשלתי - פירוט" = fnבנה_גליון({"איגרות חוב ממשלתיות", "לא סחיר איגרות חוב ממשלתיות", "לא סחיר איגרות חוב מיועדות"}, "אגח ממשלתי");

shared #"מניות מבכ ויהש" = fnבנה_גליון({"מניות מבכ ויהש"}, null);

shared #"לא סחיר מניות מבכ ויהש" = fnבנה_גליון({"לא סחיר מניות מבכ ויהש"}, null);

shared #"קרנות סל" = fnבנה_גליון({"קרנות סל"}, "קרנות");

shared #"קרנות נאמנות" = fnבנה_גליון({"קרנות נאמנות"}, "קרנות");

shared #"קרנות השקעה" = fnבנה_גליון({"קרנות השקעה"}, null);

shared #"כתבי אופציה" = fnבנה_גליון({"כתבי אופציה"}, null);

shared #"לא סחיר כתבי אופציה" = fnבנה_גליון({"לא סחיר כתבי אופציה"}, null);

shared #"אופציות" = fnבנה_גליון({"אופציות"}, null);

shared #"לא סחיר אופציות" = fnבנה_גליון({"לא סחיר אופציות"}, null);

shared #"חוזים עתידיים" = fnבנה_גליון({"חוזים עתידיים"}, null);

shared #"לא סחיר נגזרים אחרים" = fnבנה_גליון({"לא סחיר נגזרים אחרים"}, null);

shared #"מוצרים מובנים" = fnבנה_גליון({"מוצרים מובנים"}, null);

shared #"לא סחיר מוצרים מובנים" = fnבנה_גליון({"לא סחיר מוצרים מובנים"}, null);

shared #"הלוואות" = fnבנה_גליון({"הלוואות"}, null);

shared #"אפיק השקעה מובטח תשואה" = fnבנה_גליון({"אפיק השקעה מובטח תשואה"}, null);

shared #"זכויות מקרקעין" = fnבנה_גליון({"זכויות מקרקעין"}, null);

shared #"השקעה בחברות מוחזקות" = fnבנה_גליון({"השקעה בחברות מוחזקות"}, null);

shared #"נכסים אחרים" = fnבנה_גליון({"נכסים אחרים"}, null);

shared #"מסגרות אשראי" = fnבנה_גליון({"מסגרות אשראי"}, null);

shared #"יתרות התחייבות להשקעה" = fnבנה_גליון({"יתרות התחייבות להשקעה"}, null);

