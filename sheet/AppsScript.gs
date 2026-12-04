/**
 * Void Log -> Google Sheet endpoint (intake + output).
 *
 * Each entry is routed to a tab by its "kind":
 *   "out" -> "Out" tab  (urine / void)
 *   "in"  -> "In"  tab  (water intake)
 * Entries with no kind default to "Out" (back-compat).
 *
 * IDEMPOTENT: an entry is keyed by epoch + oz within its tab. If the watch
 * re-sends an entry (because Apps Script's redirected response didn't make it
 * back so the watch never saw the "ok"), the duplicate is skipped instead of
 * appended. This keeps the doctor's log clean no matter how flaky the link is.
 *
 * Columns A/B/C are always Date/Time, Volume (oz), Epoch. Extra fields are
 * written to their own NAMED columns, looked up (and created at the next free
 * column) by header via colFor_ — so any columns you add yourself (e.g. a
 * "Day of week" column) are never overwritten:
 *   - "Drink"   : beverage name for In-tab entries (defaults to "water").
 *   - "Urgency" : 0-3 urgency for Out-tab (Pee-pee) entries.
 *   - "Dev"     : TRUE for test rows (entries sent with "dev": true), so test
 *                 data is easy to spot and delete against live medical data.
 *                 Real watch entries never set it.
 *
 * The watch POSTs JSON like:
 *   { "entries": [ {"t":1718640000,"oz":8,"ml":0,"drink":"Water","urgency":-1,
 *                   "local":"2026-06-17 14:00:00","kind":"in"}, ... ] }
 * When "ml" > 0 the entry was entered in milliliters; we convert to oz rounded
 * to 2 decimals (300 ml -> 10.14). Otherwise the whole-number "oz" is used.
 *
 * The POST may also carry "deletes": [ {"t":<epoch>,"kind":"out"}, ... ] (from an
 * Undo) — each removes the row whose Epoch (col C) matches, in its tab.
 * Idempotent: a no-op if the row isn't there.
 */

var ML_PER_OZ = 29.5735;

// Volume in oz for the Sheet: ml entries convert to a 2-decimal oz, oz entries
// pass through. Keep this identical on both the write and dedup paths.
function ozFor_(en) {
  if (en.ml && en.ml > 0) {
    return Math.round(en.ml / ML_PER_OZ * 100) / 100;
  }
  return en.oz;
}

function tab_(name) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var s = ss.getSheetByName(name);
  if (!s) {
    s = ss.insertSheet(name);
  }
  if (s.getLastRow() === 0) {
    s.appendRow(['Date/Time (local)', 'Volume (oz)', 'Epoch']);
  }
  return s;
}

// A "tagged" tab for timestamped, volume-less logs. Columns differ from the
// in/out tabs: Date/Time, <header>, Epoch. Created on demand.
function namedTab_(name, header) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var s = ss.getSheetByName(name);
  if (!s) {
    s = ss.insertSheet(name);
  }
  if (s.getLastRow() === 0) {
    s.appendRow(['Date/Time (local)', header, 'Epoch']);
  }
  return s;
}

// The Events tab (life events) and Mood tab (Normal/Good/Tired).
function eventsTab_() { return namedTab_('Events', 'Event'); }
function moodTab_() { return namedTab_('Mood', 'Mood'); }

// 1-based column index of `header` in row 1; created at the next free column if
// it doesn't exist. Lets named fields coexist with any user-added columns.
function colFor_(s, header) {
  var lastCol = s.getLastColumn();
  if (lastCol >= 1) {
    var hdr = s.getRange(1, 1, 1, lastCol).getValues()[0];
    for (var i = 0; i < hdr.length; i++) {
      if (hdr[i] === header) {
        return i + 1;
      }
    }
  }
  var c = lastCol + 1;
  s.getRange(1, c).setValue(header);
  return c;
}

// 1-based row whose Epoch (col C) matches `t`, searching newest-first; 0 if none.
function rowForEpoch_(s, t) {
  var last = s.getLastRow();
  if (last < 2) {
    return 0;
  }
  var vals = s.getRange(2, 3, last - 1, 1).getValues();   // col C (Epoch)
  for (var i = vals.length - 1; i >= 0; i--) {
    if (String(vals[i][0]) === String(t)) {
      return i + 2;
    }
  }
  return 0;
}

// Set of "epoch|oz" keys already present in a tab, so re-sends don't duplicate.
function keys_(s) {
  var last = s.getLastRow();
  var set = {};
  if (last < 2) {
    return set;
  }
  var vals = s.getRange(2, 2, last - 1, 2).getValues();   // cols B (oz), C (epoch)
  for (var i = 0; i < vals.length; i++) {
    set[String(vals[i][1]) + '|' + String(vals[i][0])] = true;
  }
  return set;
}

function setup() {
  tab_('Out');
  tab_('In');
  eventsTab_();
  moodTab_();
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var blank = ss.getSheetByName('Sheet1');
  if (blank && blank.getLastRow() === 0) {
    ss.deleteSheet(blank);
  }
}

function reset() {
  ['Out', 'In'].forEach(function (n) {
    var s = tab_(n);
    var last = s.getLastRow();
    if (last > 1) {
      s.deleteRows(2, last - 1);
    }
  });
}

function doPost(e) {
  try {
    var body = JSON.parse(e.postData.contents);

    // Undo deletions first: remove the row matching each {t, kind} by epoch.
    var deletes = body.deletes || [];
    var deleted = 0;
    deletes.forEach(function (d) {
      var s = (d.kind === 'event') ? eventsTab_()
            : (d.kind === 'mood') ? moodTab_()
            : tab_(d.kind === 'in' ? 'In' : 'Out');
      var r = rowForEpoch_(s, d.t);
      if (r >= 2) {
        s.deleteRow(r);
        deleted++;
      }
    });

    var entries = body.entries || [];
    var caches = {};
    var added = 0;
    var skipped = 0;
    entries.forEach(function (en) {
      // Events go to their own tab with Date/Time, Event, Epoch (no volume).
      // Idempotent by epoch|event, mirroring the in/out epoch|oz key.
      if (en.kind === 'event') {
        var es = eventsTab_();
        if (!caches['Events']) {
          caches['Events'] = keys_(es);
        }
        var ekey = String(en.t) + '|' + String(en.event || '');
        if (caches['Events'][ekey]) {
          skipped++;
          return;
        }
        es.appendRow([en.local || '', en.event || '', en.t]);
        if (en.dev) {
          es.getRange(es.getLastRow(), colFor_(es, 'Dev')).setValue(true);
        }
        caches['Events'][ekey] = true;
        added++;
        return;
      }
      // Moods go to their own tab with Date/Time, Mood, Epoch (no volume).
      if (en.kind === 'mood') {
        var ms = moodTab_();
        if (!caches['Mood']) {
          caches['Mood'] = keys_(ms);
        }
        var mkey = String(en.t) + '|' + String(en.mood || '');
        if (caches['Mood'][mkey]) {
          skipped++;
          return;
        }
        ms.appendRow([en.local || '', en.mood || '', en.t]);
        var mr = ms.getLastRow();
        if (en.reason) {
          ms.getRange(mr, colFor_(ms, 'Reason')).setValue(en.reason);
        }
        if (en.dev) {
          ms.getRange(mr, colFor_(ms, 'Dev')).setValue(true);
        }
        caches['Mood'][mkey] = true;
        added++;
        return;
      }
      var name = (en.kind === 'in') ? 'In' : 'Out';
      var s = tab_(name);
      if (!caches[name]) {
        caches[name] = keys_(s);
      }
      var oz = ozFor_(en);
      var key = String(en.t) + '|' + String(oz);
      if (caches[name][key]) {
        skipped++;
        return;
      }
      // A/B/C base columns, then named fields in their own columns (created on
      // demand) so user-added columns are never clobbered.
      s.appendRow([en.local || '', oz, en.t]);
      var r = s.getLastRow();
      if (name === 'In') {
        s.getRange(r, colFor_(s, 'Drink')).setValue(en.drink || 'water');
      }
      if (name === 'Out' && en.urgency != null && en.urgency >= 0) {
        s.getRange(r, colFor_(s, 'Urgency')).setValue(en.urgency);
      }
      if (en.dev) {
        s.getRange(r, colFor_(s, 'Dev')).setValue(true);
      }
      caches[name][key] = true;
      added++;
    });
    // Keep the Charts dashboard current as logs arrive (best-effort: a dashboard
    // hiccup must never fail the log write the watch is waiting on).
    try { refreshDashboard(); } catch (dashErr) {}

    return ContentService
      .createTextOutput(JSON.stringify({ ok: true, added: added, skipped: skipped, deleted: deleted }))
      .setMimeType(ContentService.MimeType.JSON);
  } catch (err) {
    return ContentService
      .createTextOutput(JSON.stringify({ ok: false, error: String(err) }))
      .setMimeType(ContentService.MimeType.JSON);
  }
}

/* ----------------------------------------------------------------------------
 * Charts dashboard
 *
 * buildDashboard() — run ONCE from the Apps Script editor. It creates (or
 * rebuilds) a "Charts" tab with two small data tables and two embedded charts:
 *   - "Today":   cumulative Drink-in vs Pee-pee-out (oz) by hour for the current
 *                local day (a line chart; the running totals reset each midnight).
 *   - "Per day": total Drink-in vs Pee-pee-out (oz) for every recorded day
 *                (a column chart).
 *
 * Dev/test rows (the "Dev" column = TRUE) are excluded, so the charts reflect
 * real data only. doPost() calls refreshDashboard() after every sync, so the
 * tables — and therefore the charts — update automatically as new logs arrive
 * (and when an Undo deletes a row). The charts read whole columns, so new
 * days/hours appear without touching the chart definitions; you can freely move
 * or resize the charts and a refresh won't reset them. buildDashboard() also
 * installs an hourly trigger so the "Today" view rolls over at midnight even on
 * a day that has no logs yet.
 * ------------------------------------------------------------------------- */

var DASH_TAB = 'Charts';

function round1_(n) {
  return Math.round(n * 10) / 10;
}

// A tab's rows as [{date:'YYYY-MM-DD', hour:0-23, oz:Number}], skipping Dev test
// rows and anything without a usable timestamp. Col A is the local
// "YYYY-MM-DD HH:MM:SS" string the watch sent; Sheets may have coerced it to a
// Date, so handle both forms. Col B is the oz volume.
function dashEntries_(name, tz) {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var s = ss.getSheetByName(name);
  if (!s) {
    return [];
  }
  var last = s.getLastRow();
  if (last < 2) {
    return [];
  }
  var lastCol = s.getLastColumn();
  var hdr = s.getRange(1, 1, 1, lastCol).getValues()[0];
  var devCol = -1;
  for (var c = 0; c < hdr.length; c++) {
    if (hdr[c] === 'Dev') { devCol = c; break; }
  }
  var vals = s.getRange(2, 1, last - 1, lastCol).getValues();
  var out = [];
  for (var i = 0; i < vals.length; i++) {
    if (devCol >= 0 && vals[i][devCol] === true) {
      continue;
    }
    var local = vals[i][0];
    if (local === '' || local == null) {
      continue;
    }
    var dateStr, hour;
    if (Object.prototype.toString.call(local) === '[object Date]') {
      dateStr = Utilities.formatDate(local, tz, 'yyyy-MM-dd');
      hour = Number(Utilities.formatDate(local, tz, 'H'));
    } else {
      var str = String(local);
      dateStr = str.substring(0, 10);
      hour = parseInt(str.substring(11, 13), 10);
      if (isNaN(hour)) { hour = 0; }
    }
    out.push({ date: dateStr, hour: hour, oz: Number(vals[i][1]) || 0 });
  }
  return out;
}

// Recompute the two data tables on the Charts tab. No-op if the tab doesn't
// exist yet (run buildDashboard once to create it). Leaves the charts alone —
// their whole-column ranges pick up the new values on their own.
function refreshDashboard() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var s = ss.getSheetByName(DASH_TAB);
  if (!s) {
    return;
  }
  var tz = ss.getSpreadsheetTimeZone();
  var today = Utilities.formatDate(new Date(), tz, 'yyyy-MM-dd');
  var inE = dashEntries_('In', tz);
  var outE = dashEntries_('Out', tz);

  // Per-day totals across every recorded day.
  var dayIn = {}, dayOut = {}, daySet = {};
  inE.forEach(function (e) { dayIn[e.date] = (dayIn[e.date] || 0) + e.oz; daySet[e.date] = true; });
  outE.forEach(function (e) { dayOut[e.date] = (dayOut[e.date] || 0) + e.oz; daySet[e.date] = true; });
  var days = Object.keys(daySet).sort();
  var dayRows = days.map(function (d) {
    return [d, round1_(dayIn[d] || 0), round1_(dayOut[d] || 0)];
  });

  // Today, by hour, as a running (cumulative) total.
  var hIn = [], hOut = [];
  for (var h = 0; h < 24; h++) { hIn.push(0); hOut.push(0); }
  inE.forEach(function (e) { if (e.date === today) { hIn[e.hour] += e.oz; } });
  outE.forEach(function (e) { if (e.date === today) { hOut[e.hour] += e.oz; } });
  var hourRows = [], cIn = 0, cOut = 0;
  for (var h2 = 0; h2 < 24; h2++) {
    cIn += hIn[h2];
    cOut += hOut[h2];
    var label = (h2 < 10 ? '0' + h2 : '' + h2) + ':00';
    hourRows.push([label, round1_(cIn), round1_(cOut)]);
  }

  // Data tables sit to the RIGHT of the charts (the charts live on the left).
  // Per-day table (cols K:M). Clear stale rows first so a deleted day vanishes.
  s.getRange(1, 11, 1, 3).setValues([['Date', 'Drink in (oz)', 'Pee-pee out (oz)']]);
  if (s.getMaxRows() > 1) {
    s.getRange(2, 11, s.getMaxRows() - 1, 3).clearContent();
  }
  if (dayRows.length) {
    s.getRange(2, 11, dayRows.length, 3).setValues(dayRows);
  }

  // Today table (cols O:Q) — always 24 rows, so no clearing needed.
  s.getRange(1, 15, 1, 3).setValues([['Hour — ' + today, 'Drink in (oz)', 'Pee-pee out (oz)']]);
  s.getRange(2, 15, 24, 3).setValues(hourRows);

  // Daily balance table (cols S:T): each day's net gap = Drink in minus Pee-pee
  // out for that day. Hovers around zero (positive = more in than out, negative
  // = more out than in) instead of climbing like a running total.
  var gapRows = days.map(function (d) {
    return [d, round1_((dayIn[d] || 0) - (dayOut[d] || 0))];
  });
  s.getRange(1, 19, 1, 2).setValues([['Date', 'In - out (oz)']]);
  if (s.getMaxRows() > 1) {
    s.getRange(2, 19, s.getMaxRows() - 1, 3).clearContent();
  }
  if (gapRows.length) {
    s.getRange(2, 19, gapRows.length, 2).setValues(gapRows);
  }
}

function buildDashboard() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var s = ss.getSheetByName(DASH_TAB);
  if (!s) {
    s = ss.insertSheet(DASH_TAB);
  }
  // Start clean so re-running doesn't stack duplicate charts.
  s.getCharts().forEach(function (c) { s.removeChart(c); });
  s.clearContents();
  refreshDashboard();

  // Today: cumulative line, bound to whole columns O:Q. Anchored on the left.
  var today = s.newChart()
    .asLineChart()
    .addRange(s.getRange('O:Q'))
    .setNumHeaders(1)
    .setOption('title', 'Today — cumulative fluid in vs out (oz)')
    .setOption('legend', { position: 'top' })
    .setOption('colors', ['#1a73e8', '#f9ab00'])
    .setOption('hAxis', { title: 'Hour of day' })
    .setOption('vAxis', { title: 'oz (running total)' })
    .setPosition(2, 1, 0, 0)
    .build();
  s.insertChart(today);

  // Per day: columns, bound to whole columns K:M. Anchored on the left, below.
  var perDay = s.newChart()
    .asColumnChart()
    .addRange(s.getRange('K:M'))
    .setNumHeaders(1)
    .setOption('title', 'Per day — total fluid in vs out (oz)')
    .setOption('legend', { position: 'top' })
    .setOption('colors', ['#1a73e8', '#f9ab00'])
    .setOption('hAxis', { title: 'Date' })
    .setOption('vAxis', { title: 'oz' })
    .setPosition(22, 1, 0, 0)
    .build();
  s.insertChart(perDay);

  // Daily balance: net gap (in minus out) per day as a column chart (bars above
  // and below zero) — cols S:T. Anchored on the left, below the per-day chart.
  var balance = s.newChart()
    .asColumnChart()
    .addRange(s.getRange('S:T'))
    .setNumHeaders(1)
    .setOption('title', 'Daily balance — fluid in minus out (oz)')
    .setOption('legend', { position: 'none' })
    .setOption('colors', ['#1a73e8'])
    .setOption('hAxis', { title: 'Date' })
    .setOption('vAxis', { title: 'oz (in - out)' })
    .setPosition(42, 1, 0, 0)
    .build();
  s.insertChart(balance);

  // Hourly refresh so the "Today" view rolls over at midnight even with no logs
  // yet. (Logging also refreshes immediately via doPost.) Idempotent: drop any
  // refreshDashboard trigger we made before so re-running doesn't pile them up.
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'refreshDashboard') {
      ScriptApp.deleteTrigger(t);
    }
  });
  ScriptApp.newTrigger('refreshDashboard').timeBased().everyHours(1).create();
}

// Standalone "By Hour" view: volume by hour-of-day (0-23), two lines — Out
// (voids, event-based) and In (intake). The In line is SPREAD: each intake log's
// volume is distributed evenly across the time since the previous intake log, so
// one big drink doesn't spike a single hour. Lives on its own "By Hour" tab,
// untouched by refreshDashboard, and refreshed hourly by its own trigger. Run
// once from the editor to (re)create it.
function buildHourlyVolumeChart() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var outSh = ss.getSheetByName('Out');
  var inSh = ss.getSheetByName('In');
  if (!outSh || !inSh) throw new Error('Missing Out/In sheet');

  function colL(n) {
    var s = '';
    while (n > 0) { var m = (n - 1) % 26; s = String.fromCharCode(65 + m) + s; n = Math.floor((n - m - 1) / 26); }
    return s;
  }
  function findCol(sheet, nm) {
    var hdr = sheet.getRange(1, 1, 1, sheet.getLastColumn()).getValues()[0];
    for (var i = 0; i < hdr.length; i++) { if (String(hdr[i]).trim() === nm) return i + 1; }
    throw new Error('Column not found: ' + nm + ' on ' + sheet.getName());
  }
  var OV = colL(findCol(outSh, 'Volume (oz)'));
  var OT = colL(findCol(outSh, 'Time of day'));

  var sh = ss.getSheetByName('By Hour');
  if (sh) { sh.getCharts().forEach(function (c) { sh.removeChart(c); }); sh.clear(); }
  else { sh = ss.insertSheet('By Hour'); }

  sh.getRange('A1').setValue('Volume by time of day').setFontWeight('bold').setFontSize(12);
  sh.getRange('A2').setValue('Metric:');
  sh.getRange('B2').setValue('Average');
  sh.getRange('B2').setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(['Sum', 'Average'], true).setAllowInvalid(false).build()
  );

  sh.getRange('A4').setValue('Hour');
  sh.getRange('B4').setValue('Out (oz)');
  sh.getRange('C4').setValue('In (oz)');
  sh.getRange('A4:C4').setFontWeight('bold');

  var hrs = [];
  for (var h = 0; h < 24; h++) { hrs.push([h]); }
  sh.getRange(5, 1, 24, 1).setValues(hrs);

  // Out: live aggregation straight off the Out tab (instant, recalcs on new
  // rows). Sum -> SUMIF (0 for empty hours); Average -> AVERAGEIF (per void).
  // In: read the spread helpers refreshByHour() computes — col K cumulative,
  // col L per-day. Toggle via B2. Hours listed 0..23 so the line is always sorted.
  for (var r = 5; r <= 28; r++) {
    var hc = '$A' + r;
    sh.getRange(r, 2).setFormula('=IF($B$2="Sum",SUMIF(Out!$' + OT + ':$' + OT + ',' + hc + ',Out!$' + OV + ':$' + OV + '),IFERROR(AVERAGEIF(Out!$' + OT + ':$' + OT + ',' + hc + ',Out!$' + OV + ':$' + OV + '),))');
    sh.getRange(r, 3).setFormula('=IF($B$2="Sum",$K' + r + ',$L' + r + ')');
  }
  sh.getRange(5, 2, 24, 2).setNumberFormat('0.0');

  // Compute the In spread now, then keep it fresh with a dedicated hourly trigger
  // (idempotent: drop any prior one so re-running doesn't pile them up).
  refreshByHour();
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'refreshByHour') { ScriptApp.deleteTrigger(t); }
  });
  ScriptApp.newTrigger('refreshByHour').timeBased().everyHours(1).create();

  sh.hideColumns(11, 4); // K:N spread helpers

  var chart = sh.newChart()
    .asLineChart()
    .addRange(sh.getRange('A4:C28'))
    .setNumHeaders(1)
    .setOption('title', 'Volume by time of day (oz)')
    .setOption('hAxis', { title: 'Hour of day', viewWindow: { min: 0, max: 23 } })
    .setOption('vAxis', { title: 'oz' })
    .setOption('legend', { position: 'bottom' })
    .setOption('pointSize', 4)
    .setOption('width', 640)
    .setOption('height', 380)
    .setPosition(4, 5, 10, 0)
    .build();
  sh.insertChart(chart);
  sh.setColumnWidth(1, 60);
  SpreadsheetApp.flush();
}

// Recompute the In (intake) spread for the "By Hour" tab and write it to the
// hidden helpers: col K = cumulative oz per hour-of-day, col L = per-day average
// (cumulative / number of distinct days with intake). Each intake log's volume is
// spread EVENLY across the gap since the previous intake log, then accumulated
// into hour-of-day buckets second-by-second (so a long gap that crosses several
// hours splits the volume across all of them). No-op if the tab isn't there yet;
// safe to run on a trigger. Skips Dev test rows.
function refreshByHour() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sh = ss.getSheetByName('By Hour');
  var inSh = ss.getSheetByName('In');
  if (!sh || !inSh) { return; }
  var tz = ss.getSpreadsheetTimeZone();

  var sum = [];
  for (var i = 0; i < 24; i++) { sum.push(0); }
  var numDays = 1;

  var last = inSh.getLastRow();
  if (last >= 2) {
    var lastCol = inSh.getLastColumn();
    var hdr = inSh.getRange(1, 1, 1, lastCol).getValues()[0];
    var devCol = -1;
    for (var c = 0; c < hdr.length; c++) { if (hdr[c] === 'Dev') { devCol = c; break; } }
    var vals = inSh.getRange(2, 1, last - 1, lastCol).getValues();

    // Build [{t: epochSeconds, oz}] from col A (Date/Time) + col B (oz), sorted.
    var ev = [];
    for (var r = 0; r < vals.length; r++) {
      if (devCol >= 0 && vals[r][devCol] === true) { continue; }
      var a = vals[r][0];
      var oz = Number(vals[r][1]) || 0;
      if (a === '' || a == null || oz <= 0) { continue; }
      var ms;
      if (Object.prototype.toString.call(a) === '[object Date]') { ms = a.getTime(); }
      else { var d = new Date(String(a).replace(' ', 'T')); if (isNaN(d.getTime())) { continue; } ms = d.getTime(); }
      ev.push({ t: Math.floor(ms / 1000), oz: oz });
    }
    ev.sort(function (x, y) { return x.t - y.t; });

    var daySet = {};
    for (var k = 0; k < ev.length; k++) {
      var cur = ev[k];
      daySet[Utilities.formatDate(new Date(cur.t * 1000), tz, 'yyyy-MM-dd')] = true;
      // First event (no prior interval) or a non-increasing timestamp: drop the
      // whole volume into the log's own hour.
      if (k === 0 || cur.t <= ev[k - 1].t) {
        sum[Number(Utilities.formatDate(new Date(cur.t * 1000), tz, 'H'))] += cur.oz;
        continue;
      }
      var a0 = ev[k - 1].t, b0 = cur.t;
      var rate = cur.oz / (b0 - a0); // oz per second over the gap
      var t = a0, guard = 0;
      while (t < b0 && guard < 100000) {
        guard++;
        var dt = new Date(t * 1000);
        var hh = Number(Utilities.formatDate(dt, tz, 'H'));
        var toNext = 3600 - (Number(Utilities.formatDate(dt, tz, 'm')) * 60 + Number(Utilities.formatDate(dt, tz, 's')));
        if (toNext <= 0) { toNext = 3600; }
        var segEnd = Math.min(t + toNext, b0);
        sum[hh] += rate * (segEnd - t);
        t = segEnd;
      }
    }
    numDays = Object.keys(daySet).length || 1;
  }

  var sumRows = [], avgRows = [];
  for (var h2 = 0; h2 < 24; h2++) {
    sumRows.push([Math.round(sum[h2] * 10) / 10]);
    avgRows.push([Math.round(sum[h2] / numDays * 10) / 10]);
  }
  sh.getRange('K1').setValue('In spread sum (oz)');
  sh.getRange('L1').setValue('In spread /day (oz)');
  sh.getRange('N1').setValue('In days');
  sh.getRange('N2').setValue(numDays);
  sh.getRange(5, 11, 24, 1).setValues(sumRows);
  sh.getRange(5, 12, 24, 1).setValues(avgRows);
}
