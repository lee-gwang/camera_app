/**
 * 냥캠 사용량·인프라 대시보드 (Apps Script, 시트에 묶인 스크립트). 1시간마다 sync().
 *
 * 시트:
 *  - 대시보드      : 무료 한도 대비 사용률(Firestore 실측, 익명 로그인, STUN, TURN),
 *                    사용자 패턴(평균·최대·상위 5명), 연결 1회당 Firestore 비용과 하루 최대 연결 수 추정.
 *                    '상태' 열(정상/주의/위험)은 나중에 알림 조건으로 쓴다.
 *  - 일별          : 최근 30일 일별 추이 (사용자 수, 연결, 시청, 데이터량, Firestore 읽기·쓰기).
 *  - raw           : Firestore usage/{uid}/days/{yyyy-MM-dd} 문서 원본.
 *  - 사용자별 합계 : raw 피벗.
 *
 * 데이터 출처:
 *  - 앱 기록 (usage 문서): 뷰어 연결 1회가 끝날 때 1번 씀. 날짜는 기기 현지 날짜.
 *  - Firestore 읽기·쓰기·삭제 실측: Cloud Monitoring API. 무료 한도는 미국 태평양 자정에 초기화되므로
 *    Firestore 수치의 '오늘'은 태평양 날짜 기준이다.
 *
 * 설치: 시트 → 확장 프로그램 → Apps Script → 이 파일과 appsscript.json 붙여넣기
 *       → setup() 한 번 실행 (권한 허용) → 이후 1시간마다 sync() 자동 실행.
 *       Cloud Monitoring API가 프로젝트에서 켜져 있어야 Firestore 실측이 나온다.
 */

// Firebase 프로젝트 ID는 코드에 안 넣는다: Apps Script → 프로젝트 설정 → 스크립트 속성에 FIREBASE_PROJECT_ID 추가
// (값은 로컬 local.env의 FIREBASE_PROJECT_ID)
const PROJECT_ID = PropertiesService.getScriptProperties().getProperty('FIREBASE_PROJECT_ID') || '';
const DATABASE_ID = '(default)';
const RAW_SHEET = 'raw';
const SUMMARY_SHEET = '사용자별 합계';
const DAILY_SHEET = '일별';
const DASH_SHEET = '대시보드';
const TZ = 'Asia/Seoul';
const QUOTA_TZ = 'America/Los_Angeles';

/** 무료 한도 (2026-12 확인). 바뀌면 여기만 고치면 된다. */
const LIMITS = {
  firestoreReadsPerDay: 50000,
  firestoreWritesPerDay: 20000,
  firestoreDeletesPerDay: 20000,
  firestoreStorageGiB: 1,
  authDailyUsers: 3000, // Identity Platform으로 업그레이드된 Spark 프로젝트 기준
  turnGBPerMonth: 1000, // Cloudflare TURN/SFU 합산 무료 이그레스
  turnUsdPerGB: 0.05,
};
const WARN = 0.7;
const DANGER = 0.9;

const HEADER = ['사용자', '날짜', '플랫폼', '연결시도', '성공', '실패', '시청(분)',
  '수신(MB)', '직접', 'STUN', 'TURN', 'TURN(MB)'];

function sync() {
  const usage = fetchUsage_();
  const ops = withEstimate_(fetchFirestoreOps_(), usage);
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const raw = writeRaw_(ss, usage);
  ensureSummary_(ss, raw);
  writeDaily_(ss, usage, ops);
  writeDashboard_(ss, usage, ops);
}

// ---------- 데이터 가져오기 ----------

function fetchUsage_() {
  const url = 'https://firestore.googleapis.com/v1/projects/' + PROJECT_ID +
    '/databases/' + encodeURIComponent(DATABASE_ID) + '/documents:runQuery';
  const body = { structuredQuery: { from: [{ collectionId: 'days', allDescendants: true }] } };
  const text = fetch_(url, { method: 'post', contentType: 'application/json', payload: JSON.stringify(body) });

  const rows = [];
  for (const item of JSON.parse(text)) {
    const doc = item.document;
    if (!doc) continue;
    // .../documents/usage/{uid}/days/{day}
    const parts = doc.name.split('/');
    const f = doc.fields || {};
    rows.push({
      uid: parts[parts.length - 3],
      day: parts[parts.length - 1],
      platform: str_(f.platform),
      attempts: num_(f.connectAttempts),
      success: num_(f.connectSuccess),
      fail: num_(f.connectFail),
      watchMin: num_(f.watchSeconds) / 60,
      bytes: num_(f.bytesReceived),
      direct: num_(f.routeDirect),
      stun: num_(f.routeStun),
      turn: num_(f.routeTurn),
      turnBytes: num_(f.turnBytes),
      quota: quotaAttempts_(f.quotaAttempts, parts[parts.length - 1], num_(f.connectAttempts)),
    });
  }
  rows.sort((a, b) => (a.day === b.day ? (a.uid < b.uid ? -1 : 1) : a.day < b.day ? 1 : -1));
  return rows;
}

/** Firestore 문서 읽기·쓰기·삭제 실측 (태평양 날짜별 합계, 최근 31일). 실패하면 { error }. */
function fetchFirestoreOps_() {
  const end = new Date();
  const start = new Date(end.getTime() - 31 * 86400000);
  const kinds = { read: 'document/read_count', write: 'document/write_count', delete: 'document/delete_count' };
  const byDay = {};
  try {
    for (const kind in kinds) {
      let pageToken = '';
      do {
        const params = [
          'filter=' + encodeURIComponent('metric.type="firestore.googleapis.com/' + kinds[kind] + '"'),
          'interval.startTime=' + start.toISOString(),
          'interval.endTime=' + end.toISOString(),
          'aggregation.alignmentPeriod=3600s',
          'aggregation.perSeriesAligner=ALIGN_SUM',
          'aggregation.crossSeriesReducer=REDUCE_SUM',
          'pageSize=1000',
        ];
        if (pageToken) params.push('pageToken=' + encodeURIComponent(pageToken));
        const url = 'https://monitoring.googleapis.com/v3/projects/' + PROJECT_ID + '/timeSeries?' + params.join('&');
        const json = JSON.parse(fetch_(url, { method: 'get' }));
        for (const ts of json.timeSeries || []) {
          for (const p of ts.points || []) {
            const day = Utilities.formatDate(new Date(Date.parse(p.interval.endTime) - 1), QUOTA_TZ, 'yyyy-MM-dd');
            byDay[day] = byDay[day] || { read: 0, write: 0, delete: 0 };
            byDay[day][kind] += Number(p.value.int64Value || p.value.doubleValue || 0);
          }
        }
        pageToken = json.nextPageToken || '';
      } while (pageToken);
    }
  } catch (e) {
    return { error: String(e.message || e).slice(0, 300), byDay: {} };
  }
  return { byDay: byDay };
}

/**
 * 연결 수를 태평양 날짜별로 (앱이 quotaAttempts.{태평양 날짜}에 기록).
 * 이 필드가 생기기 전 기록분은 태평양 날짜를 모르니 기기 날짜로 둔다.
 */
function quotaAttempts_(v, deviceDay, attempts) {
  const out = {};
  let known = 0;
  const fields = (v && v.mapValue && v.mapValue.fields) || {};
  for (const d in fields) {
    out[d] = num_(fields[d]);
    known += out[d];
  }
  if (attempts > known) out[deviceDay] = (out[deviceDay] || 0) + attempts - known;
  return out;
}

/** Monitoring 실측을 못 쓰면 (Spark 요금제는 결제 등록 필요) 앱 기록 연결 수로 추정. 키는 태평양 날짜. */
const EST = { readsPerConn: 3, writesPerConn: 3 }; // 쓰기: offer·answer·사용량 기록, 읽기: 양쪽 스냅샷
function withEstimate_(ops, usage) {
  if (!ops.error) return ops;
  const byDay = {};
  for (const r of usage) {
    for (const day in r.quota) {
      const d = byDay[day] = byDay[day] || { read: 0, write: 0, delete: 0 };
      d.read += r.quota[day] * EST.readsPerConn;
      d.write += r.quota[day] * EST.writesPerConn;
    }
  }
  return { byDay: byDay, estimated: true, billing: /billing/i.test(ops.error), error: ops.error };
}

// ---------- 시트 쓰기 ----------

function writeRaw_(ss, usage) {
  const sheet = ss.getSheetByName(RAW_SHEET) || ss.insertSheet(RAW_SHEET);
  sheet.clearContents();
  sheet.getRange(1, 1, 1, HEADER.length).setValues([HEADER]).setFontWeight('bold');
  const rows = usage.map((r) => [r.uid, r.day, r.platform, r.attempts, r.success, r.fail,
    round_(r.watchMin, 1), round_(r.bytes / 1e6, 1), r.direct, r.stun, r.turn, round_(r.turnBytes / 1e6, 1)]);
  if (rows.length) sheet.getRange(2, 1, rows.length, HEADER.length).setValues(rows);
  sheet.setFrozenRows(1);
  return sheet;
}

/** 사용자별 합계 피벗 (raw 열 전체를 잡아 두어서 행 수가 바뀌어도 그대로 동작). */
function ensureSummary_(ss, raw) {
  if (ss.getSheetByName(SUMMARY_SHEET)) return;
  const summary = ss.insertSheet(SUMMARY_SHEET);
  const pivot = summary.getRange('A1').createPivotTable(raw.getRange('A:G'));
  pivot.addRowGroup(1); // 사용자
  pivot.addPivotValue(4, SpreadsheetApp.PivotTableSummarizeFunction.SUM); // 연결시도
  pivot.addPivotValue(5, SpreadsheetApp.PivotTableSummarizeFunction.SUM); // 성공
  pivot.addPivotValue(6, SpreadsheetApp.PivotTableSummarizeFunction.SUM); // 실패
  pivot.addPivotValue(7, SpreadsheetApp.PivotTableSummarizeFunction.SUM); // 시청(분)
}

function writeDaily_(ss, usage, ops) {
  const sheet = ss.getSheetByName(DAILY_SHEET) || ss.insertSheet(DAILY_SHEET);
  sheet.clear();
  const header = ['날짜', '사용자 수', '연결시도', '성공', '실패', '성공률', '시청(분)', '1인당 시청(분)',
    '수신(GB)', 'TURN(GB)', 'Firestore 읽기*', 'Firestore 쓰기*', 'Firestore 삭제*'];
  const rows = [];
  for (let i = 0; i < 30; i++) {
    const day = dayString_(new Date(Date.now() - i * 86400000), TZ);
    const quotaDay = dayString_(new Date(Date.now() - i * 86400000), QUOTA_TZ);
    const a = aggregate_(usage.filter((r) => r.day === day));
    const fs = ops.byDay[quotaDay] || {};
    rows.push([day, a.users, a.attempts, a.success, a.fail, a.attempts ? a.success / a.attempts : '',
      round_(a.watchMin, 1), a.users ? round_(a.watchMin / a.users, 1) : 0,
      round_(a.bytes / 1e9, 3), round_(a.turnBytes / 1e9, 3),
      fs.read === undefined ? '' : fs.read, fs.write === undefined ? '' : fs.write,
      fs.delete === undefined ? '' : fs.delete]);
  }
  sheet.getRange(1, 1, 1, header.length).setValues([header]).setFontWeight('bold');
  sheet.getRange(2, 1, rows.length, header.length).setValues(rows);
  sheet.getRange(2, 6, rows.length, 1).setNumberFormat('0%');
  sheet.getRange(rows.length + 3, 1).setValue(
    '* Firestore 수치는 무료 한도 기준인 미국 태평양 날짜로 집계 (한국 시간 오후 5시, 여름엔 4시에 날짜가 바뀜).' +
    (ops.estimated ? ' 추정값 (연결 수 × 연결 1회당 읽기·쓰기). 실측은 결제 등록(Blaze) 후 Cloud Monitoring으로.' : ''))
    .setFontColor('#666666');
  sheet.setFrozenRows(1);
  sheet.autoResizeColumns(1, header.length);
}

function writeDashboard_(ss, usage, ops) {
  const sheet = ss.getSheetByName(DASH_SHEET) || ss.insertSheet(DASH_SHEET, 0);
  sheet.clear();
  const now = new Date();
  const today = dayString_(now, TZ);
  const month = today.slice(0, 7);
  const since30 = dayString_(new Date(now.getTime() - 29 * 86400000), TZ);
  const quotaToday = dayString_(now, QUOTA_TZ);

  const todayAgg = aggregate_(usage.filter((r) => r.day === today));
  const monthAgg = aggregate_(usage.filter((r) => r.day.slice(0, 7) === month));
  const last30 = usage.filter((r) => r.day >= since30);
  const agg30 = aggregate_(last30);
  const fsDay = quotaToday;
  const fsToday = ops.byDay[fsDay] || { read: 0, write: 0, delete: 0 };

  // 오늘 연결 1회당 Firestore 비용 (실측 ÷ 앱 기록). 오늘 연결이 없으면 최근 30일 기준.
  const fs30 = Object.keys(ops.byDay).reduce((s, d) => {
    s.read += ops.byDay[d].read; s.write += ops.byDay[d].write; return s;
  }, { read: 0, write: 0 });
  const basis = todayAgg.attempts ? { ops: fsToday, n: todayAgg.attempts } : { ops: fs30, n: agg30.attempts };
  const readsPerConn = basis.n ? basis.ops.read / basis.n : 0;
  const writesPerConn = basis.n ? basis.ops.write / basis.n : 0;
  const maxConnPerDay = Math.min(
    readsPerConn ? LIMITS.firestoreReadsPerDay / readsPerConn : Infinity,
    writesPerConn ? LIMITS.firestoreWritesPerDay / writesPerConn : Infinity);

  const routes = monthAgg.direct + monthAgg.stun + monthAgg.turn;
  const turnGB = monthAgg.turnBytes / 1e9;
  const allGB = monthAgg.bytes / 1e9;

  const out = [];
  const sections = [];
  const pctCells = []; // [행, 열, 칸 수] 퍼센트 서식
  const title = (t) => { sections.push(out.length + 1); out.push([t, '', '', '', '', '']); };
  const head = () => out.push(['항목', '사용량', '무료 한도', '남은 양', '사용률', '상태']);
  const quota = (label, used, limit) => {
    pctCells.push([out.length + 1, 5, 1]);
    const ratio = limit ? used / limit : '';
    out.push([label, round_(used, 3), limit, limit ? round_(Math.max(limit - used, 0), 3) : '', ratio, status_(ratio)]);
  };
  const line = (label, value, note) => out.push([label, value, note || '', '', '', '']);
  const blank = () => out.push(['', '', '', '', '', '']);

  out.push(['냥캠 인프라·사용량 대시보드', '', '', '', '', '']);
  out.push(['갱신: ' + Utilities.formatDate(now, TZ, 'yyyy-MM-dd HH:mm') + ' (1시간마다)',
    '', '', '', '', '']);
  blank();

  title('1. Firebase Firestore — 시그널링·사용량 기록 (태평양 날짜 ' + fsDay + ', 한국 오후 5시 초기화' + (ops.estimated ? ', 추정' : '') + ')');
  head();
  const est = ops.estimated ? ' (추정)' : '';
  quota('문서 읽기 (일)' + est, fsToday.read, LIMITS.firestoreReadsPerDay);
  quota('문서 쓰기 (일)' + est, fsToday.write, LIMITS.firestoreWritesPerDay);
  quota('문서 삭제 (일)' + est, fsToday.delete, LIMITS.firestoreDeletesPerDay);
  if (ops.estimated) {
    line('추정 방식', '연결 1회당 읽기 ' + EST.readsPerConn + ' / 쓰기 ' + EST.writesPerConn,
      ops.billing ? '실측(Cloud Monitoring)은 결제 등록(Blaze) 필요. 실측은 콘솔 Firestore > 사용량 탭' : ops.error);
  }
  line('저장 용량', '콘솔에서 확인', '무료 ' + LIMITS.firestoreStorageGiB + ' GiB (usage 문서 1개 ≈ 0.3 KB)');
  line('연결 1회당 읽기 / 쓰기', round_(readsPerConn, 1) + ' / ' + round_(writesPerConn, 1),
    ops.estimated ? '추정값' : todayAgg.attempts ? '오늘 실측 ÷ 오늘 연결 수' : '최근 30일 실측 ÷ 연결 수');
  line('하루 최대 연결 수 (추정)', isFinite(maxConnPerDay) ? Math.floor(maxConnPerDay) : '데이터 부족',
    '무료 한도 ÷ 연결 1회당 비용 (카메라 대기 중 읽기 포함)');
  blank();

  title('2. Firebase 익명 로그인');
  head();
  quota('오늘 연결한 사용자', todayAgg.users, LIMITS.authDailyUsers);
  line('', '', '앱만 열고 연결 안 한 사용자는 빠짐 → 실제 DAU는 이보다 많을 수 있음');
  blank();

  title('3. 연결 경로 (이번 달 ' + month + ', 성공한 연결 기준)');
  out.push(['경로', '연결 수', '비율', '비용', '', '']);
  pctCells.push([out.length + 1, 3, 1], [out.length + 2, 3, 1], [out.length + 3, 3, 1]);
  out.push(['직접 (같은 와이파이·IPv6)', monthAgg.direct, routes ? monthAgg.direct / routes : '', '무료 (서버 안 거침)', '', '']);
  out.push(['STUN (Cloudflare → Google 백업)', monthAgg.stun, routes ? monthAgg.stun / routes : '', '무료·무제한', '', '']);
  out.push(['TURN (중계)', monthAgg.turn, routes ? monthAgg.turn / routes : '', '아직 설정 안 함', '', '']);
  blank();

  title('4. TURN 중계 데이터 (이번 달, Cloudflare)');
  head();
  quota('TURN 중계량 (GB)', turnGB, LIMITS.turnGBPerMonth);
  line('예상 초과 비용 (USD)', round_(Math.max(turnGB - LIMITS.turnGBPerMonth, 0) * LIMITS.turnUsdPerGB, 2),
    '초과분 $' + LIMITS.turnUsdPerGB + '/GB');
  quota('최악의 경우: 전부 TURN이면 (GB)', allGB, LIMITS.turnGBPerMonth);
  blank();

  title('5. 사용 패턴');
  out.push(['항목', '오늘', '이번 달', '최근 30일', '', '']);
  out.push(['활성 사용자', todayAgg.users, monthAgg.users, agg30.users, '', '']);
  out.push(['연결 시도', todayAgg.attempts, monthAgg.attempts, agg30.attempts, '', '']);
  pctCells.push([out.length + 1, 2, 3]);
  out.push(['성공률', rate_(todayAgg), rate_(monthAgg), rate_(agg30), '', '']);
  out.push(['총 시청 (시간)', round_(todayAgg.watchMin / 60, 1), round_(monthAgg.watchMin / 60, 1),
    round_(agg30.watchMin / 60, 1), '', '']);
  out.push(['수신 데이터 (GB)', round_(todayAgg.bytes / 1e9, 3), round_(monthAgg.bytes / 1e9, 3),
    round_(agg30.bytes / 1e9, 3), '', '']);
  out.push(['1인당 하루 평균 시청 (분)', perUserDay_(usage.filter((r) => r.day === today)),
    perUserDay_(usage.filter((r) => r.day.slice(0, 7) === month)), perUserDay_(last30), '', '']);
  out.push(['1인당 하루 평균 연결 (회)', perUserDay_(usage.filter((r) => r.day === today), 'attempts'),
    perUserDay_(usage.filter((r) => r.day.slice(0, 7) === month), 'attempts'), perUserDay_(last30, 'attempts'), '', '']);
  out.push(['1인당 하루 평균 데이터 (MB)', perUserDay_(usage.filter((r) => r.day === today), 'bytes'),
    perUserDay_(usage.filter((r) => r.day.slice(0, 7) === month), 'bytes'), perUserDay_(last30, 'bytes'), '', '']);
  blank();

  title('6. 많이 쓰는 사용자 Top 5 (최근 30일)');
  out.push(['사용자', '시청 (분)', '연결 시도', '수신 (MB)', '사용한 날', '하루 최대 시청 (분)']);
  for (const u of topUsers_(last30, 5)) {
    out.push([u.uid, round_(u.watchMin, 1), u.attempts, round_(u.bytes / 1e6, 1), u.days, round_(u.maxDayMin, 1)]);
  }

  sheet.getRange(1, 1, out.length, 6).setValues(out);
  sheet.getRange(1, 1).setFontSize(14).setFontWeight('bold');
  sheet.getRange(2, 1).setFontColor('#666666');
  for (const r of sections) {
    sheet.getRange(r, 1, 1, 6).setFontWeight('bold').setBackground('#e8eaf6');
    sheet.getRange(r + 1, 1, 1, 6).setFontWeight('bold');
  }
  for (const c of pctCells) sheet.getRange(c[0], c[1], 1, c[2]).setNumberFormat('0.0%');
  for (let r = 1; r <= out.length; r++) {
    const s = out[r - 1][5];
    if (s === '주의') sheet.getRange(r, 6).setBackground('#fff3cd');
    if (s === '위험') sheet.getRange(r, 6).setBackground('#f8d7da').setFontWeight('bold');
    if (s === '정상') sheet.getRange(r, 6).setBackground('#d4edda');
  }
  sheet.setColumnWidth(1, 300);
  sheet.setColumnWidths(2, 5, 130);
}

// ---------- 집계 ----------

function aggregate_(rows) {
  const a = { users: 0, attempts: 0, success: 0, fail: 0, watchMin: 0, bytes: 0,
    direct: 0, stun: 0, turn: 0, turnBytes: 0 };
  const uids = {};
  for (const r of rows) {
    uids[r.uid] = true;
    for (const k of ['attempts', 'success', 'fail', 'watchMin', 'bytes', 'direct', 'stun', 'turn', 'turnBytes']) {
      a[k] += r[k];
    }
  }
  a.users = Object.keys(uids).length;
  return a;
}

/** (사용자, 날짜) 한 칸당 평균. field: watchMin(분) | attempts(회) | bytes(MB). */
function perUserDay_(rows, field) {
  if (!rows.length) return 0;
  const key = field || 'watchMin';
  const total = rows.reduce((s, r) => s + r[key], 0);
  return round_((key === 'bytes' ? total / 1e6 : total) / rows.length, 1);
}

function topUsers_(rows, n) {
  const byUid = {};
  for (const r of rows) {
    const u = byUid[r.uid] = byUid[r.uid] || { uid: r.uid, watchMin: 0, attempts: 0, bytes: 0, days: 0, maxDayMin: 0 };
    u.watchMin += r.watchMin;
    u.attempts += r.attempts;
    u.bytes += r.bytes;
    u.days += 1;
    u.maxDayMin = Math.max(u.maxDayMin, r.watchMin);
  }
  return Object.keys(byUid).map((k) => byUid[k]).sort((a, b) => b.watchMin - a.watchMin).slice(0, n);
}

function rate_(a) {
  return a.attempts ? a.success / a.attempts : '';
}

function status_(ratio) {
  if (ratio === '') return '';
  return ratio >= DANGER ? '위험' : ratio >= WARN ? '주의' : '정상';
}

// ---------- 공통 ----------

/** 처음 한 번: 동기화 1회 + 1시간마다 sync 트리거 (중복 생성 방지). */
function setup() {
  for (const t of ScriptApp.getProjectTriggers()) {
    if (t.getHandlerFunction() === 'sync') ScriptApp.deleteTrigger(t);
  }
  ScriptApp.newTrigger('sync').timeBased().everyHours(1).create();
  sync();
}

function fetch_(url, opts) {
  const res = UrlFetchApp.fetch(url, Object.assign({
    // X-Goog-User-Project: 할당량·API 사용 설정을 Apps Script 기본 프로젝트가 아니라 catcam 프로젝트로.
    headers: { Authorization: 'Bearer ' + ScriptApp.getOAuthToken(), 'X-Goog-User-Project': PROJECT_ID },
    muteHttpExceptions: true,
  }, opts));
  if (res.getResponseCode() !== 200) {
    throw new Error(url.split('?')[0].split('/').slice(2, 3) + ' ' + res.getResponseCode() + ': ' +
      res.getContentText().slice(0, 300));
  }
  return res.getContentText();
}

function dayString_(date, tz) {
  return Utilities.formatDate(date, tz, 'yyyy-MM-dd');
}

function round_(v, digits) {
  const m = Math.pow(10, digits);
  return Math.round(v * m) / m;
}

function num_(v) {
  if (!v) return 0;
  if (v.integerValue !== undefined) return Number(v.integerValue);
  if (v.doubleValue !== undefined) return Number(v.doubleValue);
  return 0;
}

function str_(v) {
  return v && v.stringValue !== undefined ? v.stringValue : '';
}
