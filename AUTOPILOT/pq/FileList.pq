// FileList - לפי הגדרות[מקור]: "GitHub" או "מקומי". שתי הגרסאות מחזירות אותן עמודות.
if Text.Lower(Text.Trim(הגדרות[#"מקור"])) = "github" then FileList_GitHub else #"FileList_מקומי"
