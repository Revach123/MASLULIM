// עזרי לוגיקה טהורים (חישובי רבעונים, שמות קבצים). המשיכה עצמה מהאתר קורית
// בתוך דף ה-CMA (ראה background.js) כדי לשלוח בקשות same-origin בדיוק כמו
// ה-bookmarklet - זה מה שעובר את חסימת ה-WAF.

export const SYSTEM_CODE = { "ביטוח": "in", "גמל": "gm", "פנסיה": "pn" };

// סוגי הדוחות נקראים בכל ריצה מ-REPORT_SOURCES_PATH ב-GitHub (שינוי שם לא דורש
// עדכון תוסף). הרשימה כאן היא גיבוי בלבד - אם הקובץ חסר או לא תקין.
// כל מקור נמשך בבקשה נפרדת; sys דורס את הקוד שנגזר מ-SystemName (בשם הקובץ
// וב-dedup) - נחוץ ל-71100187, שהפריטים שלו מסומנים "פנסיה" כמו הדוח הרגיל.
export const REPORT_SOURCES_PATH = "cma/report_sources.json";
export const DEFAULT_REPORT_SOURCES = [
  { name: "נכס בודד - ביטוח/גמל/פנסיה", reportType: "71100184,71100185,71100190" },
  { name: "הבטחת תשואה - פנסיה מקיפה", reportType: "71100187", sys: "ca" },
];

// מחזיר רשימת מקורות תקינה, או null אם המבנה לא תקין. sys עובר לשם קובץ ולכן מוגבל.
export function parseReportSources(json) {
  const list = json && json.sources;
  if (!Array.isArray(list) || list.length === 0) return null;
  const out = [];
  for (const s of list) {
    if (!s || typeof s.reportType !== "string" || !/^\d+(,\d+)*$/.test(s.reportType)) return null;
    if (s.sys !== undefined && (typeof s.sys !== "string" || !/^[a-z0-9]{1,8}$/.test(s.sys))) return null;
    out.push({ name: typeof s.name === "string" ? s.name : s.reportType, reportType: s.reportType, ...(s.sys ? { sys: s.sys } : {}) });
  }
  return out;
}

export function base64ToUtf8(b64) {
  return new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));
}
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
