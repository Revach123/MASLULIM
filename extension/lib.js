// עזרי לוגיקה טהורים (חישובי רבעונים, שמות קבצים). המשיכה עצמה מהאתר קורית
// בתוך דף ה-CMA (ראה background.js) כדי לשלוח בקשות same-origin בדיוק כמו
// ה-bookmarklet - זה מה שעובר את חסימת ה-WAF.

export const SYSTEM_CODE = { "ביטוח": "in", "גמל": "gm", "פנסיה": "pn" };
export const REPORT_TYPE = "71100184,71100185,71100190";
// 71100187 = נכס בודד PUBLIC אפיק השקעה מובטח תשואה - רק חברות פנסיה מקיפה
// (כ-9 חברות), קובץ אחד לרבעון. נמשך בנפרד מהרשימה הראשית כי ה-SystemName
// של הפריטים הוא "פנסיה" כמו הדוח הרגיל - בלי קוד ייעודי הוא היה מתבלבל
// (ב-dedup וגם בשם הקובץ) עם הדוח הרגיל של אותה חברה/רבעון.
export const GUARANTEED_RETURN_REPORT_TYPE = "71100187";
export const GUARANTEED_RETURN_SYSTEM_CODE = "ca";
export const CMA_ORIGIN = "https://cmainfo.cma.gov.il";
export const CMA_PAGE = "https://cmainfo.cma.gov.il/publicreports";

export function currentQuarter() {
  const now = new Date();
  return { year: now.getFullYear(), quarter: Math.ceil((now.getMonth() + 1) / 3) };
}

export function prevQuarter(year, quarter) {
  return quarter === 1 ? { year: year - 1, quarter: 4 } : { year, quarter: quarter - 1 };
}

export function recentQuarters(count) {
  const list = [];
  let { year, quarter } = currentQuarter();
  for (let i = 0; i < count; i++) {
    list.push({ year, quarter });
    ({ year, quarter } = prevQuarter(year, quarter));
  }
  return list;
}

export function latestPerCompanyInQuarter(items) {
  const byKey = {};
  for (const item of items) {
    const key = `${item.LegalId}_${item.__sys || item.SystemName}`;
    const existing = byKey[key];
    if (!existing || new Date(item.StatusDate || 0) > new Date(existing.StatusDate || 0)) {
      byKey[key] = item;
    }
  }
  return Object.values(byKey);
}

// זהה בדיוק ל-bookmarklet: קוד רבעון (2 ספרות) וקוד שנה (2 ספרות) מתוך
// ReportPeriodDesc, למשל "2026 רבעון 2" -> "0226".
export function quarterCode(periodDesc) {
  const m = (periodDesc || "").match(/רבעון\s*(\d)/);
  return m ? String(m[1]).padStart(2, "0") : "00";
}
export function yearCode(periodDesc) {
  const m = (periodDesc || "").match(/(\d{4})/);
  return m ? m[1].slice(2) : "00";
}

// שם קובץ זהה בדיוק ל-bookmarklet הישן: {LegalId}_{sys}_{QQ}{YY}
export function buildBaseFilename(item) {
  const sys = item.__sys || SYSTEM_CODE[item.SystemName] || item.SystemName || "xx";
  const period = item.ReportPeriodDesc || "";
  return `${item.LegalId || item.DocumentId}_${sys}_${quarterCode(period)}${yearCode(period)}`;
}

export function utf8ToBase64(str) {
  const bytes = new TextEncoder().encode(str);
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}
