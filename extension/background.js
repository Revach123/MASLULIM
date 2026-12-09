import {
  REPORT_SOURCES_PATH,
  DEFAULT_REPORT_SOURCES,
  parseReportSources,
  base64ToUtf8,
  CMA_ORIGIN,
  CMA_PAGE,
  currentQuarter,
  prevQuarter,
  recentQuarters,
  latestPerCompanyInQuarter,
  buildBaseFilename,
  utf8ToBase64,
} from "./lib.js";
import { readManifest, commitFiles, verifyRepo, getFileBase64 } from "./github.js";
import { runPolicy, requestPolicyStop, POLICY_ALARM } from "./policy.js";

const ALARM = "cma-daily";
const INCREMENTAL_QUARTERS = 4;
const BACKFILL_EMPTY_STREAK_STOP = 6;
const BACKFILL_MAX_QUARTERS = 80;
const COMMIT_BATCH = 50;
const COMMIT_GAP_MS = 1200; // המתנה בין commits כדי לא לעורר secondary rate limit
const DOWNLOAD_DELAY_MS = 300;
// תיקייה מקומית אחת (שטוחה) בתיקיית ההורדות - כל הקבצים יחד, כמו ה-bookmarklet.
// ב-git הם נשמרים מחולקים לרבעונים; מקומית הכל במקום אחד.
const LOCAL_FOLDER = "דוחות רבעוניים - רשות שוק ההון";

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// שומר עותק מקומי בתיקיית ההורדות (תיקייה אחת שטוחה).
async function saveLocal(base64, filename) {
  try {
    await chrome.downloads.download({
      url: "data:application/octet-stream;base64," + base64,
      filename: `${LOCAL_FOLDER}/${filename}`,
      conflictAction: "overwrite",
      saveAs: false,
    });
  } catch (e) {
    console.warn("local save failed", filename, e);
  }
}

async function getConfig() {
  const { config } = await chrome.storage.local.get("config");
  const c = config || {};
  // ניקוי רווחים/שורות נסתרים שנדבקו יחד עם הטוקן (גורם ל-401 Bad credentials)
  if (c.token) c.token = c.token.replace(/\s+/g, "");
  c.owner = c.owner || "Revach123";  // ברירות מחדל - הרפו של הפרויקט; נשאר רק להזין טוקן
  c.repo = c.repo || "MASLULIM";
  c.branch = c.branch || "main";
  if (c.owner) c.owner = c.owner.trim();
  if (c.repo) c.repo = c.repo.trim();
  return c;
}
// התקדמות מובנית לריצות הדוחות (בדיקה, היסטוריה, סנכרון מקומי) - לפס ההתקדמות בחלונית.
// pct: 0-100; head: שורת שלב; detail: שורת פירוט; startedAt: לזמן שעבר.
let runStartedAt = 0;
async function setProg(pct, head, detail) {
  await setStatus({ progress: detail || head, prog: { pct: Math.max(0, Math.min(100, Math.round(pct))), head, detail: detail || "", startedAt: runStartedAt } });
}

async function setStatus(patch) {
  const { status } = await chrome.storage.local.get("status");
  await chrome.storage.local.set({ status: { ...(status || {}), ...patch } });
}

// ----- הרצה בתוך דף ה-CMA (same-origin, בדיוק כמו ה-bookmarklet) -----

async function waitForTabComplete(tabId, timeoutMs = 45000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const tab = await chrome.tabs.get(tabId);
    if (tab.status === "complete") return;
    await sleep(500);
  }
}

// session משותף לטאב ה-CMA, כדי שנוכל לשחזר אותו אם כרום מסלק/סוגר אותו
// כשעוברים לחלון אחר.
let session = null;
// דגל עצירה - נדלק כשהמשתמש לוחץ "עצור".
let stopRequested = false;

// תמיד מייצרים טאב רקע ייעודי משלנו (לא משתמשים בטאב שהמשתמש פתח), כדי
// שניווט/רענון מצד המשתמש לא יפיל את הריצה. הטאב נסגר בסוף הריצה.
async function ensureCmaTab() {
  if (session) {
    try {
      const t = await chrome.tabs.get(session.tabId);
      if (t && t.status === "complete") return session;
      await waitForTabComplete(session.tabId, 20000);
      return session;
    } catch {
      session = null; // הטאב נסגר/סולק - ניצור חדש
    }
  }
  const tab = await chrome.tabs.create({ url: CMA_PAGE, active: false });
  try { await chrome.tabs.update(tab.id, { autoDiscardable: false }); } catch { /* ignore */ }
  await waitForTabComplete(tab.id);
  await sleep(3000); // זמן ל-SPA לסיים redirect/טעינה לפני הזרקה
  session = { tabId: tab.id, createdByUs: true };
  return session;
}

// מריץ בתוך הדף. אם המסגרת נעלמה (ניווט/רענון/סגירה) - יוצר טאב טרי ומנסה שוב.
async function execInTab(func, args) {
  let lastErr;
  for (let attempt = 1; attempt <= 4; attempt++) {
    const s = await ensureCmaTab();
    try {
      await waitForTabComplete(s.tabId, 20000); // לא להזריק באמצע טעינה/ניווט
      const [res] = await chrome.scripting.executeScript({ target: { tabId: s.tabId, frameIds: [0] }, func, args, world: "MAIN" });
      return res?.result;
    } catch (e) {
      lastErr = e;
      // "Frame with ID 0 was removed" / טאב נסגר - נשמיד ונשחזר טאב חדש
      try { if (session) await chrome.tabs.remove(session.tabId); } catch { /* ignore */ }
      session = null;
      await sleep(1500 * attempt);
    }
  }
  throw lastErr;
}

// שומר את ה-service worker חי לאורך הריצה (מונע השהיה כשעוברים חלון).
let keepAliveTimer = null;
function startKeepAlive() {
  if (keepAliveTimer) return;
  keepAliveTimer = setInterval(() => chrome.runtime.getPlatformInfo(() => {}), 20000);
}
function stopKeepAlive() {
  if (keepAliveTimer) clearInterval(keepAliveTimer);
  keepAliveTimer = null;
}

// מושך רבעון עם ניסיונות חוזרים, כדי שגם אם הטאב עוד "מתחמם" - לחיצה אחת
// תספיק. 403 אמיתי לא מנסים שוב.
async function fetchReportsResilient(year, quarter, reportType) {
  let last;
  for (let attempt = 1; attempt <= 5; attempt++) {
    const resp = await execInTab(pageFetchQuarter, [year, quarter, reportType]);
    if (resp && !resp.__error) return resp;
    last = resp;
    if (resp && resp.status === 403) return resp; // חסימת WAF אמיתית - אין טעם לנסות שוב
    await sleep(1500 * attempt); // 1.5s, 3s, 4.5s, 6s
  }
  return last;
}

// כל מקור בבקשה נפרדת. המקור הראשון הוא הראשי: שגיאה בו מוחזרת כמו קודם (זיהוי
// חסימה). כישלון במקור משני רק מדלג עליו ברבעון הזה. פריטים ממקור עם sys מתויגים
// ב-__sys כדי שה-dedup ושם הקובץ יבדילו אותם מהדוח הרגיל של אותה חברה/רבעון.
async function fetchQuarterResilient(year, quarter, sources) {
  const items = [];
  for (let i = 0; i < sources.length; i++) {
    const src = sources[i];
    const resp = await fetchReportsResilient(year, quarter, src.reportType);
    if (!resp || resp.__error) {
      if (i === 0) return resp;
      continue;
    }
    for (const it of resp.items || []) items.push(src.sys ? { ...it, __sys: src.sys } : it);
  }
  return { items };
}

async function loadReportSources(cfg, branch) {
  try {
    const b64 = await getFileBase64(cfg.token, cfg.owner, cfg.repo, branch, REPORT_SOURCES_PATH);
    const parsed = parseReportSources(JSON.parse(base64ToUtf8(b64)));
    if (parsed) return parsed;
    notify("קובץ סוגי הדוחות לא תקין", `${REPORT_SOURCES_PATH} - משתמש ברשימת ברירת המחדל שבתוסף.`);
  } catch (e) {
    console.warn("report sources load failed - using defaults", e);
  }
  return DEFAULT_REPORT_SOURCES;
}

// הפונקציות הבאות מוזרקות ורצות בתוך הדף עצמו:
function pageFetchQuarter(year, quarter, reportType) {
  return fetch("/api/PublicReporting/GetPublicReports", {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    credentials: "include",
    body: JSON.stringify({
      corporation: null,
      fromYear: year,
      fromQuarter: quarter,
      toYear: year,
      toQuarter: quarter,
      reportFromDate: null,
      reportToDate: null,
      investmentName: null,
      reportType,
      systemField: "",
      statusReport: 1,
    }),
  })
    .then(async (r) => {
      const ct = r.headers.get("content-type") || "";
      if (!r.ok) return { __error: true, status: r.status };
      if (!ct.includes("application/json")) return { __error: true, status: r.status, nonJson: true };
      const data = await r.json();
      return { items: Array.isArray(data) ? data : [] };
    })
    .catch((e) => ({ __error: true, message: String(e) }));
}

function pageDownloadDoc(documentId, ext) {
  // פותח zip עם קובץ בודד (כמו ה-bookmarklet); xlsx אמיתי הוא גם zip ולכן מזוהה לפי שמות הקבצים הפנימיים.
  const unz = async (buf) => {
    const dv = new DataView(buf), u8 = new Uint8Array(buf);
    let e = u8.length - 22;
    while (e >= 0 && dv.getUint32(e, true) !== 0x06054b50) e--;
    if (e < 0) return null;
    const cd = dv.getUint32(e + 16, true);
    if (dv.getUint32(cd, true) !== 0x02014b50) return null;
    const method = dv.getUint16(cd + 10, true), csize = dv.getUint32(cd + 20, true), nlen = dv.getUint16(cd + 28, true), lh = dv.getUint32(cd + 42, true);
    const name = new TextDecoder().decode(u8.subarray(cd + 46, cd + 46 + nlen));
    const start = lh + 30 + dv.getUint16(lh + 26, true) + dv.getUint16(lh + 28, true);
    const data = u8.subarray(start, start + csize);
    if (method === 0) return { name, bytes: data };
    if (method === 8) {
      const out = await new Response(new Blob([data]).stream().pipeThrough(new DecompressionStream("deflate-raw"))).arrayBuffer();
      return { name, bytes: new Uint8Array(out) };
    }
    return null;
  };
  return fetch(`/api/PublicReporting/downloadFiles?IdDoc=${documentId}&extention=${ext}`, {
    credentials: "include",
  })
    .then(async (r) => {
      if (!r.ok) return { __error: true, status: r.status };
      let buf = await r.arrayBuffer();
      let outExt = String(ext || "xlsx").toLowerCase();
      const head = new Uint8Array(buf, 0, 2);
      if (head[0] === 80 && head[1] === 75) {
        const z = await unz(buf);
        if (z && !/^(\[Content_Types\]|_rels\/|xl\/|docProps\/)/.test(z.name)) {
          buf = z.bytes.buffer.slice(z.bytes.byteOffset, z.bytes.byteOffset + z.bytes.byteLength);
          outExt = z.name.split(".").pop().toLowerCase();
        } else if (outExt === "zip") {
          outExt = "xlsx"; // zip שהוא בעצם חוברת xlsx
        }
      }
      const bytes = new Uint8Array(buf);
      let binary = "";
      const chunk = 0x8000;
      for (let i = 0; i < bytes.length; i += chunk) binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
      return { base64: btoa(binary), ext: outExt };
    })
    .catch((e) => ({ __error: true, message: String(e) }));
}

// ----- CSV ל-Power Query -----
function manifestCsv(manifest, owner, repo, branch) {
  const cols = ["DocumentId", "LegalId", "ParentCorpName", "SystemName", "ReportPeriodDesc", "StatusDate", "year", "quarter", "path", "content_api_url"];
  const esc = (v) => {
    const s = v === null || v === undefined ? "" : String(v);
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const rows = Object.values(manifest.documents).sort((a, b) => {
    if (a.year !== b.year) return b.year - a.year;
    if (a.quarter !== b.quarter) return b.quarter - a.quarter;
    return (a.ParentCorpName || "").localeCompare(b.ParentCorpName || "", "he");
  });
  const lines = [cols.join(",")];
  for (const r of rows) {
    const apiUrl = `https://api.github.com/repos/${owner}/${repo}/contents/${r.path}?ref=${branch}`;
    lines.push(cols.map((c) => esc(c === "content_api_url" ? apiUrl : r[c])).join(","));
  }
  return "﻿" + lines.join("\n") + "\n";
}

async function collectAndCommit(mode) {
  const cfg = await getConfig();
  if (!cfg.token || !cfg.owner || !cfg.repo) {
    await setStatus({ running: false, needsSetup: true, lastError: "חסרות הגדרות GitHub (owner/repo/token)" });
    notify("נדרשת הגדרה", "פתח את הגדרות התוסף והזן repo + טוקן GitHub.");
    return;
  }
  const branch = cfg.branch || "main";
  stopRequested = false;
  runStartedAt = Date.now();
  await setStatus({ running: true, needsSetup: false, blocked: false, tokenInvalid: false, lastError: null, mode, progress: "בודק חיבור ל-GitHub...",
    prog: { pct: 0, head: mode === "backfill" ? "משיכת היסטוריה" : "בדיקה ומשיכה", detail: "בודק חיבור ל-GitHub...", startedAt: runStartedAt } });

  // בדיקת טוקן מראש (fail-fast) - כדי לא לבזבז הורדות אם הטוקן לא תקף/בלי כתיבה
  try {
    const repoInfo = await verifyRepo(cfg.token, cfg.owner, cfg.repo);
    if (repoInfo && repoInfo.permissions && repoInfo.permissions.push === false) {
      await setStatus({ running: false, tokenInvalid: true, progress: "", lastRun: Date.now(),
        dailyPullLastRun: Date.now(), dailyPullLastRunOk: false,
        lastError: "לטוקן אין הרשאת כתיבה. צור טוקן עם Contents: Read and write ועדכן בהגדרות." });
      notify("אין הרשאת כתיבה", "הטוקן קורא אך לא כותב. צור טוקן עם Contents: Read and write.");
      return;
    }
  } catch (e) {
    const msg = String(e.message || e);
    await setStatus({ running: false, tokenInvalid: true, progress: "", lastRun: Date.now(),
      dailyPullLastRun: Date.now(), dailyPullLastRunOk: false,
      lastError: `בדיקת החיבור ל-GitHub נכשלה (${msg.match(/HTTP \d+/)?.[0] || "שגיאה"}). ודא שהטוקן תקף ושייך לחשבון ${cfg.owner}.` });
    notify("חיבור GitHub נכשל", "הטוקן לא תקף או לא שייך לחשבון/repo הנכון. עדכן בהגדרות.");
    return;
  }

  await setProg(0, "הכנה", "פותח את אתר רשות שוק ההון...");
  startKeepAlive();
  const { createdByUs } = await ensureCmaTab();
  try {
    const manifest = await readManifest(cfg.token, cfg.owner, cfg.repo, branch);
    if (!manifest.documents) manifest.documents = {};
    const sources = await loadReportSources(cfg, branch);

    const quarters = mode === "backfill" ? buildBackfillQuarters() : recentQuarters(INCREMENTAL_QUARTERS);

    let downloaded = 0, failed = 0, skippedExt = 0, emptyStreak = 0, batch = [];
    const newNames = [];
    const failedNames = []; // דוחות שההורדה שלהם נכשלה - מוצגים בחלונית
    // איסוף רשימת החברות שהגישו בכל רבעון, לחישוב הדשבורד
    const submittedByQ = {}; // "YYYYQn" -> Set(LegalId_System)
    const orderedQ = [];     // סדר הרבעונים שנבדקו (מהחדש לישן)

    // דחיפה מקבילה: כל אצווה נדחפת ל-git ברקע בזמן שהמשיכה ממשיכה. ה-commits
    // עצמם מסודרים בשרשרת (אחד בכל פעם) כדי למנוע התנגשות בתוך אותה ריצה.
    let commitChain = Promise.resolve();
    let commitError = null;
    const enqueueFlush = () => {
      if (batch.length === 0 || commitError) return;
      const n = batch.length;
      const files = [
        ...batch,
        { path: "manifest.json", base64: utf8ToBase64(JSON.stringify(manifest, null, 2) + "\n") },
        { path: "manifest.csv", base64: utf8ToBase64(manifestCsv(manifest, cfg.owner, cfg.repo, branch)) },
      ];
      batch = [];
      commitChain = commitChain
        .then(async () => {
          await commitFiles(cfg.token, cfg.owner, cfg.repo, branch, files, `Add ${n} report file(s) [${mode}]`);
          await sleep(COMMIT_GAP_MS);
        })
        .catch((e) => { commitError = e; });
    };

    // ===== שלב 1: סריקת הרשימה המלאה ובניית הדשבורד לפני שמתחילים להוריד =====
    const quarterItems = {}; // qKey -> items[]
    let firstQuarter = true;
    let scanned = 0;
    for (const { year, quarter } of quarters) {
      if (stopRequested) break;
      scanned++;
      await setProg(20 * (scanned - 1) / quarters.length, `שלב 1/2: סריקת רשימות (${scanned})`, `סורק את הרשימה: ${year}Q${quarter}...`);
      const resp = await fetchQuarterResilient(year, quarter, sources);
      if (!resp || resp.__error) {
        const status = resp?.status;
        if (status === 403 || (firstQuarter && resp?.nonJson)) {
          await setStatus({ running: false, blocked: true, progress: "", lastError: `נחסם (status=${status || "?"}). ודא שהדף publicreports נטען ומציג נתונים, ונסה שוב.` });
          notify("נחסם ע\"י האתר", "פתח את publicreports בטאב, ודא שהוא מציג דוחות, ונסה שוב.");
          return;
        }
        firstQuarter = false;
        continue;
      }
      firstQuarter = false;

      const items = latestPerCompanyInQuarter(resp.items || []);
      const qKey = `${year}Q${quarter}`;
      submittedByQ[qKey] = new Set(items.map((it) => `${it.LegalId}_${it.__sys || it.SystemName}`));
      orderedQ.push(qKey);
      quarterItems[qKey] = items;
      await updateDashboard(manifest, submittedByQ, orderedQ); // בונה את הדשבורד תוך כדי הסריקה
      if (items.length === 0) {
        emptyStreak++;
        if (mode === "backfill" && emptyStreak >= BACKFILL_EMPTY_STREAK_STOP) break;
      } else {
        emptyStreak = 0;
      }
    }

    // ===== שלב 2: הורדה ודחיפה, לפי הרשימה שנסרקה =====
    const totalItems = orderedQ.reduce((a, k) => a + (quarterItems[k] || []).length, 0);
    let checked = 0;
    const dlHead = () => `שלב 2/2: נבדקו ${checked}/${totalItems} · הורדו ${downloaded}` + (failed ? ` · נכשלו ${failed}` : "");
    const dlPct = () => 20 + 78 * (totalItems ? checked / totalItems : 1);
    for (const qKey of orderedQ) {
      if (stopRequested || commitError) break;
      const items = quarterItems[qKey] || [];
      const year = parseInt(qKey);
      const quarter = parseInt(qKey.split("Q")[1]);

      for (const item of items) {
        if (stopRequested) break;
        checked++;
        if (checked % 25 === 0) await setProg(dlPct(), dlHead(), `בודק ${qKey}...`);
        if (!item.DocumentId) continue;
        const key = String(item.DocumentId);
        // קובץ שנשמר בעבר כ-zip יימשך שוב וימיר ל-xlsx.
        if (manifest.documents[key] && !/\.zip$/i.test(manifest.documents[key].path)) continue;

        // רק קבצי אקסל. כל סיומת אחרת (zip, pdf, ...) מדולגת ולא נשמרת.
        const reqExt = String(item.fileExt || "xlsx").toLowerCase().replace(/^\./, "");
        const base = buildBaseFilename(item);
        // הדוח העדכני ביותר גובר: דוחות קודמים של אותה חברה/סוג/רבעון יוצאים מה-manifest,
        // והחדש נשמר תחת אותו שם (דורס, בלי סיומת DocumentId).
        const dir = `reports/${year}Q${quarter}/`;
        const superseded = Object.entries(manifest.documents).filter(([, d]) => d.path.startsWith(dir + base + ".") || d.path.startsWith(dir + base + "_"));
        if (superseded.some(([, d]) => new Date(d.StatusDate || 0) > new Date(item.StatusDate || 0))) continue;

        await setProg(dlPct(), dlHead(), `מוריד ${year}Q${quarter}: ${item.ParentCorpName || key}`);
        const dl = await execInTab(pageDownloadDoc, [item.DocumentId, reqExt]);
        const ext = dl && dl.ext;
        if (!dl || dl.__error || !dl.base64) {
          failed++;
          const why = dl && dl.__error ? `: ${String(dl.__error).slice(0, 80)}` : "";
          failedNames.push(`${base} ${qKey} (${item.ParentCorpName || key})${why}`);
        } else if (ext !== "xlsx" && ext !== "xls") {
          skippedExt++; // לא אקסל (גם אחרי פתיחת zip) - מדולג
        } else {
          const path = `reports/${year}Q${quarter}/${base}.${ext}`;
          for (const [k] of superseded) delete manifest.documents[k];
          batch.push({ path, base64: dl.base64 });
          await saveLocal(dl.base64, path.split("/").pop()); // עותק מקומי שטוח
          manifest.documents[key] = {
            DocumentId: key, LegalId: item.LegalId || "", ParentCorpName: item.ParentCorpName || "",
            SystemName: item.SystemName || "", ReportPeriodDesc: item.ReportPeriodDesc || "",
            StatusDate: item.StatusDate || "", year, quarter, path,
          };
          downloaded++;
          newNames.push(item.ParentCorpName || key);
          if (batch.length >= COMMIT_BATCH) {
            enqueueFlush(); // דוחף ברקע, לא חוסם את המשך המשיכה
            await updateDashboard(manifest, submittedByQ, orderedQ);
          }
        }
        if (commitError) throw commitError;
        await sleep(DOWNLOAD_DELAY_MS);
      }
      await updateDashboard(manifest, submittedByQ, orderedQ); // עדכון בסוף הרבעון
    }

    enqueueFlush();
    await setProg(98, dlHead(), "משלים דחיפה ל-GitHub...");
    await commitChain; // ממתין לסיום כל הדחיפות שברקע
    if (commitError) throw commitError;

    await updateDashboard(manifest, submittedByQ, orderedQ);

    await setStatus({
      running: false, blocked: false, lastRun: Date.now(), lastMode: mode,
      // נעצר ידנית ע"י המשתמש = לא "הושלם בהצלחה היום" - לא חוסם ריצה
      // אוטומטית הבאה (ר' dailyPullLastRunOk/ranSuccessfullyToday למטה).
      dailyPullLastRun: Date.now(), dailyPullLastRunOk: !stopRequested,
      lastNewCount: downloaded, lastFailCount: failed, lastFailNames: failedNames, stopped: stopRequested,
      totalDocs: Object.keys(manifest.documents).length, lastError: null,
      progress: stopRequested ? `נעצר - ${downloaded} קבצים נמשכו עד העצירה` : "",
    });

    if (downloaded > 0) {
      chrome.action.setBadgeBackgroundColor({ color: "#2e7d32" });
      chrome.action.setBadgeText({ text: String(downloaded) });
      notify("דוחות חדשים נדחפו ל-GitHub", `${downloaded} קבצים` + (failed ? ` (${failed} נכשלו)` : "") + " — " + newNames.slice(0, 4).join(", "));
    }
  } finally {
    stopKeepAlive();
    if (createdByUs && session) {
      try { await chrome.tabs.remove(session.tabId); } catch { /* ignore */ }
      session = null;
    }
  }
}

// מחשב ומאחסן סטטיסטיקת דשבורד לכל רבעון:
//  downloaded            = כמה דוחות של הרבעון כבר בארכיון
//  readyNotDownloaded    = הגישו לרשות אך עדיין לא נמשכו אלינו
//  pending               = טרם הגישו (מי שהגיש ברבעון הקודם ולא ברבעון זה)
async function updateDashboard(manifest, submittedByQ, orderedQ) {
  // ספירת מה שהורד בפועל, לכל רבעון
  const downloadedByQ = {};
  for (const d of Object.values(manifest.documents)) {
    const k = `${d.year}Q${d.quarter}`;
    downloadedByQ[k] = (downloadedByQ[k] || 0) + 1;
  }

  const { dashboard } = await chrome.storage.local.get("dashboard");
  const byQuarter = (dashboard && dashboard.byQuarter) || {};

  for (let i = 0; i < orderedQ.length; i++) {
    const k = orderedQ[i];
    const cur = submittedByQ[k];
    if (!cur) continue;
    const submitted = cur.size;
    const downloaded = downloadedByQ[k] || 0;
    const readyNotDownloaded = Math.max(0, submitted - downloaded);

    // רבעון קודם (הישן יותר) = הבא ברשימה שמסודרת מהחדש לישן
    let pending = null;
    const prevKey = orderedQ[i + 1];
    if (prevKey && submittedByQ[prevKey]) {
      const prev = submittedByQ[prevKey];
      let miss = 0;
      for (const c of prev) if (!cur.has(c)) miss++;
      pending = miss;
    }

    byQuarter[k] = {
      year: parseInt(k), quarter: parseInt(k.split("Q")[1]),
      submitted, downloaded, readyNotDownloaded, pending,
    };
  }

  await chrome.storage.local.set({ dashboard: { byQuarter, updatedAt: Date.now() } });
}

// שומר מקומית (תיקייה אחת שטוחה) את כל הקבצים שכבר בארכיון ה-git.
// שימושי כדי למלא את התיקייה המקומית בלי למשוך שוב מהאתר, וגם במחשב חדש.
async function syncLocalFromArchive() {
  const cfg = await getConfig();
  if (!cfg.token || !cfg.owner || !cfg.repo) {
    await setStatus({ running: false, needsSetup: true, lastError: "חסרות הגדרות GitHub" });
    return;
  }
  const branch = cfg.branch || "main";
  stopRequested = false;
  runStartedAt = Date.now();
  await setStatus({ running: true, needsSetup: false, tokenInvalid: false, lastError: null, progress: "קורא רשימה מ-GitHub...",
    prog: { pct: 0, head: "סנכרון עותק מקומי", detail: "קורא רשימה מ-GitHub...", startedAt: runStartedAt } });
  startKeepAlive();
  try {
    const manifest = await readManifest(cfg.token, cfg.owner, cfg.repo, branch);
    const docs = Object.values(manifest.documents || {});
    let saved = 0, failed = 0, i = 0;
    const failedNames = [];
    for (const d of docs) {
      if (stopRequested) break;
      i++;
      await setProg(100 * (i - 1) / docs.length, `סנכרון מקומי: ${i}/${docs.length}` + (failed ? ` · נכשלו ${failed}` : ""), `שומר: ${d.ParentCorpName || d.DocumentId}`);
      try {
        const b64 = await getFileBase64(cfg.token, cfg.owner, cfg.repo, branch, d.path);
        await saveLocal(b64, d.path.split("/").pop());
        saved++;
      } catch (e) {
        failed++;
        failedNames.push(`${d.path.split("/").pop()} (${d.ParentCorpName || d.DocumentId}): ${String(e.message || e).slice(0, 80)}`);
        console.warn("sync-local failed", d.path, e);
      }
      await sleep(120);
    }
    await setStatus({ running: false, progress: "", lastError: null, lastRun: Date.now(), lastNewCount: saved, lastFailCount: failed, lastFailNames: failedNames, totalDocs: docs.length });
    notify("סנכרון מקומי הושלם", `${saved} קבצים נשמרו לתיקייה המקומית` + (failed ? ` (${failed} נכשלו)` : ""));
  } catch (e) {
    await setStatus({ running: false, progress: "", lastError: String(e.message || e) });
    notify("שגיאה בסנכרון מקומי", String(e.message || e).slice(0, 120));
  } finally {
    stopKeepAlive();
  }
}

function buildBackfillQuarters() {
  const list = [];
  let { year, quarter } = currentQuarter();
  for (let i = 0; i < BACKFILL_MAX_QUARTERS; i++) {
    list.push({ year, quarter });
    ({ year, quarter } = prevQuarter(year, quarter));
  }
  return list;
}

function notify(title, message) {
  chrome.notifications.create(`cma-${Date.now()}`, { type: "basic", iconUrl: "icons/icon128.png", title, message });
}

function isBadToken(msg) {
  return /HTTP 401/.test(msg) || /bad credentials/i.test(msg);
}

async function runSafe(mode) {
  try {
    await collectAndCommit(mode);
  } catch (e) {
    console.error("run failed", e);
    const msg = String(e.message || e);
    if (isBadToken(msg)) {
      await setStatus({ running: false, progress: "", tokenInvalid: true, lastRun: Date.now(),
        dailyPullLastRun: Date.now(), dailyPullLastRunOk: false,
        lastError: "הטוקן ל-GitHub לא תקף או פג תוקף. צור טוקן חדש (Contents: Read and write) ועדכן בהגדרות." });
      notify("טוקן GitHub לא תקף", "צור טוקן חדש (Contents: Read and write) ועדכן בהגדרות התוסף.");
    } else {
      await setStatus({ running: false, tokenInvalid: false, lastError: msg, lastRun: Date.now(),
        dailyPullLastRun: Date.now(), dailyPullLastRunOk: false });
      notify("שגיאה בריצה", msg.slice(0, 120));
    }
  }
}

// ----- קאש יומי (cma-daily בלבד - לפולסי יש כבר מנגנון עדין יותר ברמת
// חברה/קובץ בתוך policy.js, skip_complete_hours): ריצה אוטומטית (alarm/
// startup) של משיכת הדוחות הראשית שכבר הצליחה היום לא רצה שוב. לא חל על
// טריגר ידני (כפתור בחלונית) - לחיצה מפורשת תמיד מריצה. סוגר תרחיש כפילות
// אמיתי: ב-onStartup נוצר מחדש ה-ALARM עם delayInMinutes קצר *וגם* נקרא
// maybeCatchUp() - אם המחשב התעורר אחרי יותר מ-20 שעות, שתי הדרכים עלולות
// להפעיל ריצה כפולה תוך דקות. דגל ייעודי (dailyPullLastRun/Ok), לא lastRun/
// lastError הכלליים - אלה משותפים גם ל-syncLocalFromArchive (כפתור נפרד
// בחלונית, סנכרון מקומי), שגם הוא כותב אליהם לצורך תצוגת "ריצה אחרונה"
// מאוחדת ב-popup.js. בלי הפרדה, סנכרון מקומי ידני היה "מכסה" בטעות על
// המשיכה היומית האמיתית.
function todayLocalStr(d = new Date()) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}
function sameLocalDay(ts, now = Date.now()) {
  return !!ts && todayLocalStr(new Date(ts)) === todayLocalStr(new Date(now));
}
async function ranSuccessfullyToday() {
  const { status } = await chrome.storage.local.get("status");
  return !!status && sameLocalDay(status.dailyPullLastRun) && !!status.dailyPullLastRunOk;
}

async function maybeCatchUp() {
  const { status } = await chrome.storage.local.get("status");
  if (Date.now() - (status?.lastRun || 0) > 20 * 60 * 60 * 1000 && !(await ranSuccessfullyToday())) runSafe("incremental");
}

chrome.runtime.onInstalled.addListener(async () => {
  chrome.alarms.create(ALARM, { periodInMinutes: 24 * 60, delayInMinutes: 2 });
  // עדכון / טעינה מחדש של התוסף קוטעים ריצה פעילה - מצב "running" שנשאר באחסון הוא של ריצה שכבר לא קיימת.
  // מנקים מיד ובודקים בעוד דקה (בלי זה הבדיקה האוטומטית חיכתה 20 דקות לפני שזיהתה את הריצה הקטועה)
  const { status } = await chrome.storage.local.get("status");
  const st = status?.policyState;
  if (st?.running) await setStatus({ policyState: { ...st, running: false, interrupted: true, ended: Date.now(), active: [] } });
  chrome.alarms.create(POLICY_CHECK_ALARM, { periodInMinutes: 15, delayInMinutes: 1 });
  chrome.alarms.clear(POLICY_ALARM);  // הוחלף בבדיקה כל 15 דקות (POLICY_CHECK_ALARM)
});
chrome.runtime.onStartup.addListener(async () => {
  chrome.alarms.create(ALARM, { periodInMinutes: 24 * 60, delayInMinutes: 2 });
  maybeCatchUp();
  // דפדפן שעלה מחדש - שום ריצת מדיניות לא יכולה להיות פעילה; מצב "running" שנשאר מהפעלה קודמת = ריצה שנקטעה
  const { status } = await chrome.storage.local.get("status");
  const st = status?.policyState;
  if (st?.running) await setStatus({ policyState: { ...st, running: false, interrupted: true, ended: Date.now(), active: [] } });
});
chrome.alarms.onAlarm.addListener(async (a) => {
  if (a.name === ALARM) { if (!(await ranSuccessfullyToday())) runSafe("incremental"); }
  if (a.name === POLICY_CHECK_ALARM) checkPolicyTrigger();
  if (a.name === SELF_UPDATE_ALARM) checkSelfUpdate();
});

// ----- עדכון: ההוראות (אתרים, כללים, תזמונים) נמשכות מ-GitHub בכל ריצה (policy/extension_sites.json + extension_rules.json),
// כך שרוב השינויים לא דורשים עדכון תוסף. קוד - MV3 אוסר להריץ קוד מהרשת ותוסף לא יכול לכתוב לתיקייה שלו: החלונית מציגה
// כשיש גרסת קוד חדשה ב-GitHub, ואחרי שהתיקייה עודכנה (בכל דרך) התוסף מזהה את הגרסה החדשה בדיסק וטוען את עצמו מחדש.
const SELF_UPDATE_ALARM = "self-update";
async function checkSelfUpdate() {
  const loaded = chrome.runtime.getManifest().version;
  try {
    const cfg = await getConfig();
    if (cfg.token && cfg.owner && cfg.repo) {
      const b64 = await getFileBase64(cfg.token, cfg.owner, cfg.repo, cfg.branch || "main", "extension/manifest.json");
      const remote = JSON.parse(decodeURIComponent(escape(atob(b64)))).version;
      await setStatus({ extVersion: loaded, extRemoteVersion: remote, extCheckedAt: Date.now() });
    }
  } catch (e) {}
  try {
    const { status } = await chrome.storage.local.get("status");
    if (policyRunning || status?.running) return;  // לא באמצע ריצה
    const disk = await (await fetch(chrome.runtime.getURL("manifest.json"), { cache: "no-store" })).json();
    if (disk.version && disk.version !== loaded) {
      await setStatus({ extReloaded: { from: loaded, to: disk.version, at: Date.now() } });
      chrome.runtime.reload();
    }
  } catch (e) {}
}
// כפתור "טען גרסה" בחלונית: טוען מחדש את התוסף מהתיקייה בדיסק (לא באמצע ריצה).
// אם בדיסק אותה גרסה כמו הטעונה ו-GitHub חדש יותר - התיקייה עוד לא עודכנה; מחזירים הודעה בלי לטעון.
async function reloadFromDisk() {
  const loaded = chrome.runtime.getManifest().version;
  const { status } = await chrome.storage.local.get("status");
  if (policyRunning || status?.running) return { ok: false, text: "יש ריצה פעילה - אפשר לטעון גרסה אחרי שתסתיים" };
  let disk = loaded;
  try { disk = (await (await fetch(chrome.runtime.getURL("manifest.json"), { cache: "no-store" })).json()).version || loaded; } catch (e) {}
  const remote = status?.extRemoteVersion;
  if (disk === loaded && remote && remote !== loaded) {
    return { ok: false, text: `בתיקיית התוסף עדיין גרסה ${disk} (ב-GitHub ${remote}). המשימה המתוזמנת מעדכנת אותה עד שעה, או הרץ: Start-ScheduledTask -TaskName "MASLULIM extension update"` };
  }
  await setStatus({ extReloaded: { from: loaded, to: disk, at: Date.now() } });
  setTimeout(() => chrome.runtime.reload(), 300);
  return { ok: true, text: `טוען גרסה ${disk}...` };
}
chrome.alarms.get(SELF_UPDATE_ALARM).then((a) => { if (!a) chrome.alarms.create(SELF_UPDATE_ALARM, { periodInMinutes: 5, delayInMinutes: 1 }); });

// ----- מדיניות השקעה: אתרים שחוסמים שרתי ענן (ר' policy.js) -----
// הפעלה אוטומטית: כל 15 דקות בודקים ב-GitHub אם משהו השתנה - רשימת האתרים, הכללים, קובץ ההפעלה
// (policy/extension_trigger.json - שינוי בו = "תריץ עכשיו") או גרסת התוסף. השתנה -> ריצה מלאה מיד;
// לא השתנה -> ריצה רק אם עברו 24 שעות מהריצה הקודמת.
const POLICY_CHECK_ALARM = "policy-check";
const POLICY_FILES = ["policy/extension_trigger.json", "policy/extension_sites.json", "policy/extension_rules.json"];
async function policyFingerprint(cfg) {
  const parts = [chrome.runtime.getManifest().version];
  for (const f of POLICY_FILES) {
    try { parts.push(await getFileBase64(cfg.token, cfg.owner, cfg.repo, cfg.branch || "main", f)); } catch (e) { parts.push(""); }
  }
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(parts.join("\n")));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("").slice(0, 16);
}
async function checkPolicyTrigger() {
  try {
    const { status } = await chrome.storage.local.get("status");
    if (policyRunning) return;
    const st = status?.policyState;
    if (st?.running) {
      // ריצה שנקטעה (המחשב כבה / הדפדפן נסגר באמצע) נשארת "running" באחסון ולא נוקתה - בלי זה הבדיקה חוזרת כאן לנצח
      // ואף ריצה לא מתחילה. בזיכרון אין ריצה (policyRunning=false) ואין עדכון 20 דקות -> המצב ישן, מנקים וממשיכים.
      if (Date.now() - (st.updated || st.started || 0) < 20 * 60 * 1000) return;
      await setStatus({ policyState: { ...st, running: false, interrupted: true, ended: Date.now(), active: [] } });
    }
    const cfg = await getConfig();
    if (!cfg.token || !cfg.owner || !cfg.repo) return;
    const fp = await policyFingerprint(cfg);
    const { policyFingerprint: lastFp } = await chrome.storage.local.get("policyFingerprint");
    const due = Date.now() - (status?.policyLastRun || 0) > 24 * 3600 * 1000;
    await setStatus({ policyCheckedAt: Date.now(), policyNextReason: fp !== lastFp ? "עדכון ב-GitHub" : due ? "24 שעות" : "" });
    if (fp !== lastFp || due) {
      await chrome.storage.local.set({ policyFingerprint: fp });
      runPolicySafe();
    }
  } catch (e) {}
}
chrome.alarms.get(POLICY_CHECK_ALARM).then((a) => { if (!a) chrome.alarms.create(POLICY_CHECK_ALARM, { periodInMinutes: 15, delayInMinutes: 2 }); });
chrome.alarms.clear(POLICY_ALARM);

let policyRunning = false;
async function runPolicySafe() {
  if (policyRunning) return;
  policyRunning = true;
  startKeepAlive();
  try {
    const cfg = await getConfig();
    if (!cfg.token || !cfg.owner || !cfg.repo) return;
    cfg.branch = cfg.branch || "main";
    await setStatus({ policyProgress: "מתחיל..." });
    const res = await runPolicy(cfg, setStatus);
    await setStatus({ policyLastRun: Date.now(), policyLastDocs: res.docs, policyErrors: res.errors.slice(0, 5),
                      policyDiag: res.diag || [], policyProgress: "" });
  } catch (e) {
    const { status } = await chrome.storage.local.get("status");
    const st = status && status.policyState;
    await setStatus({ policyLastRun: Date.now(), policyErrors: [String(e && e.message || e)], policyProgress: "",
                      policyState: st ? { ...st, running: false, ended: Date.now(), active: [] } : null });
    // ריצה שנכשלה לגמרי - גם היא נרשמת בלוג ב-GitHub
    try {
      const cfg = await getConfig();
      const log = { extension_version: chrome.runtime.getManifest().version, updated: new Date().toISOString(), final: true,
                    failed: true, error: String(e && e.stack || e), state: st || null };
      await commitFiles(cfg.token, cfg.owner, cfg.repo, cfg.branch || "main",
        [{ path: "policy/extension_log/latest.json", base64: utf8ToBase64(JSON.stringify(log, null, 1)) }],
        "policy extension log: run failed");
    } catch (e2) {}
  } finally {
    policyRunning = false;
    stopKeepAlive();
  }
}
chrome.notifications.onClicked.addListener(() => chrome.action.setBadgeText({ text: "" }));

chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
  if (msg?.type === "run-incremental") { runSafe("incremental").then(() => sendResponse({ ok: true })); return true; }
  if (msg?.type === "run-backfill") { runSafe("backfill").then(() => sendResponse({ ok: true })); return true; }
  if (msg?.type === "reload-ext") { reloadFromDisk().then(sendResponse); return true; }
  if (msg?.type === "sync-local") { syncLocalFromArchive().then(() => sendResponse({ ok: true })); return true; }
  if (msg?.type === "check-update") { checkSelfUpdate().then(() => sendResponse({ ok: true })); return true; }
  if (msg?.type === "stop-policy") { requestPolicyStop(); sendResponse({ ok: true }); return false; }
  if (msg?.type === "run-policy") { runPolicySafe().then(() => sendResponse({ ok: true })); return true; }
  if (msg?.type === "stop") { stopRequested = true; setStatus({ progress: "עוצר..." }).then(() => sendResponse({ ok: true })); return true; }
  if (msg?.type === "verify") {
    (async () => {
      try { await verifyRepo(msg.config.token, msg.config.owner, msg.config.repo); sendResponse({ ok: true }); }
      catch (e) { sendResponse({ ok: false, error: String(e.message || e) }); }
    })();
    return true;
  }
  return false;
});
