import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Persistent on-watch log. Each entry is a Dictionary:
//   "t"      => epoch seconds (Number)
//   "oz"     => volume in whole fluid ounces (Number) — for on-watch display
//   "ml"     => raw milliliters for an ml-entered Pee-pee, else 0 (Number); the
//               Sheet uses this to store a precise 2-decimal oz (300 ml = 10.14)
//   "drink"  => beverage name for "in" entries ("Water"/"Soda"/"Core Power"/...),
//               "" for "out"; recorded in the In tab's Drink column
//   "urgency"=> 0-3 urgency for "out" entries, -1 for "in"; Out tab's Urgency column
//   "kind"   => "out" (urine / void) or "in" (water intake)
//   "local"  => "YYYY-MM-DD HH:MM:SS" wall-clock string (local time on the watch)
//   "synced" => Boolean, true once pushed to the Sheet
// Entries are written locally first so logging always works offline; syncing
// only flips the "synced" flag. Older entries with no "kind" are treated as "out".
module LogStore {

    const KEY_LOG = "log";
    const KEY_DELETES = "deletes";   // queued Sheet-row deletions (undo)

    // Cap the on-watch log so loading it never blows the app's memory budget — a
    // log that has grown too big to deserialize OOM-crashes on every operation
    // that calls entries() (add, refreshGlanceStats, sync...). Old already-synced
    // entries are dropped; the Sheet keeps the full history.
    const LOG_CAP = 50;

    // Pee-pee entry unit: "oz" (default) or "ml". Set on the Settings screen.
    function ppUnit() as String {
        var v = Application.Storage.getValue("ppUnit");
        return (v == null) ? "oz" : v as String;
    }

    function setPpUnit(u as String) as Void {
        Application.Storage.setValue("ppUnit", u);
    }

    // 1 fl oz = 29.5735 ml. Entries are always stored in oz; ml entries are
    // converted on the way in so the Sheet column stays oz.
    function mlToOz(ml as Number) as Number {
        return (ml.toFloat() / 29.5735 + 0.5).toNumber();
    }

    function ozToMl(oz as Number) as Number {
        return (oz.toFloat() * 29.5735 + 0.5).toNumber();
    }

    // Last manually-set volume, remembered per mode.
    function lastOz(kind as String) as Number {
        var v = Application.Storage.getValue("lastOz_" + kind);
        if (v == null) {
            return kind.equals("in") ? 16 : 10;   // Pee-pee default = 10 oz
        }
        return v as Number;
    }

    function setLastOz(kind as String, oz as Number) as Void {
        Application.Storage.setValue("lastOz_" + kind, oz);
    }

    function entries() as Array<Dictionary> {
        var v = Application.Storage.getValue(KEY_LOG);
        if (v == null) {
            return [];
        }
        return v as Array<Dictionary>;
    }

    function kindOf(e as Dictionary) as String {
        var k = e["kind"];
        if (k == null) {
            return "out";
        }
        return k as String;
    }

    // True for "tagged" entries — named, volume-less logs (event, mood) that route
    // to their own Sheet tabs and show without an oz amount on-watch.
    function isTagged(kind as String) as Boolean {
        return kind.equals("event") || kind.equals("mood");
    }

    // User-facing name for a kind: "Pee-pee" (out) / "Drink" (in) / "Event" / "Mood".
    function kindLabel(kind as String) as String {
        if (kind.equals("event")) {
            return "Event";
        }
        if (kind.equals("mood")) {
            return "Mood";
        }
        return kind.equals("in") ? "Drink" : "Pee-pee";
    }

    // Display name for a Drink entry's beverage: "" -> "Drink", else the stored
    // name (e.g. "Water", "Soda", "Core Power").
    function drinkLabel(drink as String?) as String {
        if (drink == null || (drink as String).length() == 0) {
            return "Drink";
        }
        return drink as String;
    }

    // Display label for an entry: Pee-pee for "out", the beverage name for "in",
    // the event/mood name for tagged entries (stored under the kind-named field).
    function entryLabel(e as Dictionary) as String {
        var k = kindOf(e);
        if (k.equals("in")) {
            return drinkLabel(e["drink"] as String?);
        }
        if (isTagged(k)) {
            var v = e[k];
            return (v == null) ? kindLabel(k) : v as String;
        }
        return "Pee-pee";
    }

    // Append a timestamped entry and return it. `ml` is the raw milliliters for
    // an ml-entered Pee-pee (0 otherwise); it lets the Sheet store a precise
    // 2-decimal oz. The local "oz" stays a whole number for on-watch display.
    // `drink` is the beverage name for "in" entries ("" for "out"). `urgency` is
    // the 0-3 urgency for "out" entries (-1 for "in").
    function add(oz as Number, kind as String, ml as Number, drink as String, urgency as Number) as Dictionary {
        var now = Time.now();
        var e = {
            "t" => now.value(),
            "oz" => oz,
            "ml" => ml,
            "drink" => drink,
            "urgency" => urgency,
            "kind" => kind,
            "local" => localStr(now),
            "synced" => false
        };
        var list = entries();
        list.add(e);
        list = pruneLog_(list);
        Application.Storage.setValue(KEY_LOG, list);
        setLastOz(kind, oz);
        refreshGlanceStatsFrom_(list);   // reuse the loaded list (no 2nd load)
        return e;
    }

    // Append a timestamped "tagged" entry — a named, volume-less log (event/mood).
    // The name is stored under a field named after the kind ("event"/"mood") so
    // entryLabel can read e[kind]. Carries oz/ml 0 and a blank drink so the rest
    // of the log machinery (sync, undo) treats it like any other entry. Routed to
    // its own Sheet tab (Events/Mood) by doPost.
    function addTagged(kind as String, name as String, extra as Dictionary?) as Dictionary {
        var now = Time.now();
        var e = {
            "t" => now.value(),
            "oz" => 0,
            "ml" => 0,
            "drink" => "",
            "urgency" => -1,
            "kind" => kind,
            "local" => localStr(now),
            "synced" => false
        };
        e[kind] = name;                 // name under the kind-named field
        if (extra != null) {            // any extra fields (e.g. a mood's reason)
            var ks = extra.keys();
            for (var i = 0; i < ks.size(); i += 1) {
                e[ks[i]] = extra[ks[i]];
            }
        }
        var list = entries();
        list.add(e);
        list = pruneLog_(list);
        Application.Storage.setValue(KEY_LOG, list);
        refreshGlanceStatsFrom_(list);   // reuse the loaded list (no 2nd load)
        return e;
    }

    function addEvent(name as String) as Dictionary {
        return addTagged("event", name, null);
    }

    // `reason` may be "" (no reason); when set it rides along in the entry and is
    // recorded in the Mood tab's Reason column.
    function addMood(name as String, reason as String) as Dictionary {
        var extra = null;
        if (reason != null && reason.length() > 0) {
            extra = { "reason" => reason };
        }
        return addTagged("mood", name, extra);
    }

    // Drop the most recent entry (undo). Returns the removed entry, or null.
    function removeLast() as Dictionary? {
        var list = entries();
        var n = list.size();
        if (n == 0) {
            return null;
        }
        var removed = list[n - 1];
        var trimmed = [] as Array<Dictionary>;
        for (var i = 0; i < n - 1; i += 1) {
            trimmed.add(list[i]);
        }
        Application.Storage.setValue(KEY_LOG, trimmed);
        refreshGlanceStats();
        return removed;
    }

    // --- Sheet-row deletions (Undo) ---------------------------------------
    // Undoing queues a delete-by-epoch so the next sync removes the matching
    // Sheet row too. Idempotent server-side (a no-op if the row was never
    // synced), so we always queue it regardless of the local "synced" flag.
    function queueDelete(e as Dictionary) as Void {
        var t = e["t"];
        if (t == null) {
            return;
        }
        var list = deletePending();
        list.add({ "t" => t, "kind" => kindOf(e) });
        Application.Storage.setValue(KEY_DELETES, list);
    }

    function deletePending() as Array<Dictionary> {
        var v = Application.Storage.getValue(KEY_DELETES);
        if (v == null) {
            return [] as Array<Dictionary>;
        }
        return v as Array<Dictionary>;
    }

    // Drop the given deletions from the queue once the Sheet has processed them.
    function clearDeletes(batch as Array<Dictionary>?) as Void {
        if (batch == null || batch.size() == 0) {
            return;
        }
        var list = deletePending();
        var keep = [] as Array<Dictionary>;
        for (var i = 0; i < list.size(); i += 1) {
            var hit = false;
            for (var j = 0; j < batch.size(); j += 1) {
                if (list[i]["t"] == batch[j]["t"]) {
                    hit = true;
                }
            }
            if (!hit) {
                keep.add(list[i]);
            }
        }
        Application.Storage.setValue(KEY_DELETES, keep);
    }

    function clearAll() as Void {
        Application.Storage.setValue(KEY_LOG, [] as Array<Dictionary>);
        refreshGlanceStats();
    }

    // Entries that still need to be pushed to the Sheet.
    function pending() as Array<Dictionary> {
        var list = entries();
        var out = [] as Array<Dictionary>;
        for (var i = 0; i < list.size(); i += 1) {
            if (list[i]["synced"] != true) {
                out.add(list[i]);
            }
        }
        return out;
    }

    function pendingCount() as Number {
        return pending().size();
    }

    // Mark every entry whose timestamp matches one in `batch` as synced.
    function markSynced(batch as Array<Dictionary>?) as Void {
        if (batch == null) {
            return;
        }
        var list = entries();
        for (var i = 0; i < list.size(); i += 1) {
            for (var j = 0; j < batch.size(); j += 1) {
                if (list[i]["t"] == batch[j]["t"]) {
                    list[i]["synced"] = true;
                }
            }
        }
        Application.Storage.setValue(KEY_LOG, list);
    }

    function isToday(e as Dictionary, today as String) as Boolean {
        var ls = e["local"];
        return ls != null && (ls as String).substring(0, 10).equals(today);
    }

    // How many entries of `kind` were logged on the current local day.
    function todayCount(kind as String) as Number {
        var today = localStr(Time.now()).substring(0, 10);
        var list = entries();
        var c = 0;
        for (var i = 0; i < list.size(); i += 1) {
            if (kindOf(list[i]).equals(kind) && isToday(list[i], today)) {
                c += 1;
            }
        }
        return c;
    }

    // Total oz of `kind` logged on the current local day.
    function todaySum(kind as String) as Number {
        var today = localStr(Time.now()).substring(0, 10);
        var list = entries();
        var sum = 0;
        for (var i = 0; i < list.size(); i += 1) {
            if (kindOf(list[i]).equals(kind) && isToday(list[i], today)) {
                var oz = list[i]["oz"];
                if (oz != null) {
                    sum += oz as Number;
                }
            }
        }
        return sum;
    }

    // Epoch (seconds) of the most recent entry of `kind`, or 0 if none. Used by
    // the menu's "time since last log" clocks.
    function lastEpoch(kind as String) as Number {
        var list = entries();
        for (var i = list.size() - 1; i >= 0; i -= 1) {
            if (kindOf(list[i]).equals(kind)) {
                var t = list[i]["t"];
                return (t == null) ? 0 : t as Number;
            }
        }
        return 0;
    }

    // "HH:MM" elapsed since epoch `t` (wall clock); "--:--" if t<=0, "99h+" if huge.
    function sinceStr(t as Number) as String {
        if (t <= 0) {
            return "--:--";
        }
        var d = Time.now().value() - t;
        if (d < 0) {
            d = 0;
        }
        var hh = d / 3600;
        var mm = (d % 3600) / 60;
        if (hh > 99) {
            return "99h+";
        }
        return hh.format("%02d") + ":" + mm.format("%02d");
    }

    // "MM-DD HH:MM" from an entry's stored local timestamp (for the history list).
    function shortStamp(e as Dictionary) as String {
        var ls = e["local"];
        if (ls == null) {
            return "";
        }
        return (ls as String).substring(5, 16);
    }

    // Friendly clock time from an entry's local timestamp, honoring the device
    // 12/24-hour setting: "3:52 PM" or "15:52".
    function clockStr(e as Dictionary) as String {
        var ls = e["local"];
        if (ls == null) {
            return "";
        }
        var s = ls as String;
        var mm = s.substring(14, 16);
        if (System.getDeviceSettings().is24Hour) {
            return s.substring(11, 16);
        }
        var hhn = s.substring(11, 13).toNumber();
        var hh = (hhn == null) ? 0 : hhn;
        var ap = (hh >= 12) ? "PM" : "AM";
        var h12 = hh % 12;
        if (h12 == 0) {
            h12 = 12;
        }
        return h12.format("%d") + ":" + mm + ap;
    }

    // Short description of the most recent entry (e.g. "8 oz OUT"), or null if empty.
    function lastEntrySummary() as String? {
        var list = entries();
        if (list.size() == 0) {
            return null;
        }
        var e = list[list.size() - 1];
        if (isTagged(kindOf(e))) {
            return entryLabel(e);          // event/mood name, no volume
        }
        var oz = e["oz"];
        var ozs = (oz == null) ? "?" : (oz as Number).format("%d");
        return ozs + " oz " + entryLabel(e);
    }

    // Keep the log bounded: all unsynced entries (still need to reach the Sheet)
    // plus the most recent ones, up to LOG_CAP. Drops the OLDEST already-synced
    // entries beyond the cap (they're safe in the Sheet). Returns the kept list.
    function pruneLog_(list as Array<Dictionary>) as Array<Dictionary> {
        var n = list.size();
        if (n <= LOG_CAP) {
            return list;
        }
        var excess = n - LOG_CAP;          // # of old synced entries to drop
        var kept = [] as Array<Dictionary>;
        for (var i = 0; i < n; i += 1) {
            if (excess > 0 && list[i]["synced"] == true) {
                excess -= 1;               // drop this old, already-synced entry
            } else {
                kept.add(list[i]);
            }
        }
        return kept;
    }

    // Load, prune, and (if it shrank) re-save the stored log. Called on app open
    // so a log that has already grown too large gets trimmed back to a loadable
    // size before anything else touches it.
    function pruneStored_() as Void {
        var list = entries();
        var pruned = pruneLog_(list);
        if (pruned.size() != list.size()) {
            Application.Storage.setValue(KEY_LOG, pruned);
        }
    }

    // Cache today's count+oz totals into small Storage keys the glance can read
    // cheaply (the glance can't afford to load the whole log). Call after any
    // change to the log.
    function refreshGlanceStats() as Void {
        refreshGlanceStatsFrom_(entries());
    }

    // Single pass over a pre-loaded list. add()/addTagged() pass the list they
    // already hold so a log only deserializes ONCE per log (a second full load of
    // a big log is what OOM-crashes the watch).
    function refreshGlanceStatsFrom_(list as Array<Dictionary>) as Void {
        var today = localStr(Time.now()).substring(0, 10);
        var outN = 0;
        var outOz = 0;
        var inN = 0;
        var inOz = 0;
        var outLast = 0;
        var inLast = 0;
        for (var i = 0; i < list.size(); i += 1) {
            var e = list[i];
            var k = kindOf(e);
            var t = e["t"];
            if (k.equals("out")) {
                if (t != null) { outLast = t as Number; }
                if (isToday(e, today)) {
                    outN += 1;
                    var oz = e["oz"];
                    if (oz != null) { outOz += oz as Number; }
                }
            } else if (k.equals("in")) {
                if (t != null) { inLast = t as Number; }
                if (isToday(e, today)) {
                    inN += 1;
                    var oz2 = e["oz"];
                    if (oz2 != null) { inOz += oz2 as Number; }
                }
            }
        }
        Application.Storage.setValue("g_day", today);
        Application.Storage.setValue("g_outN", outN);
        Application.Storage.setValue("g_outOz", outOz);
        Application.Storage.setValue("g_inN", inN);
        Application.Storage.setValue("g_inOz", inOz);
        Application.Storage.setValue("g_outLast", outLast);
        Application.Storage.setValue("g_inLast", inLast);
    }

    // Cheap today's-total reads straight from the cached glance keys — no full-log
    // scan. Valid for the current local day (refreshGlanceStats keeps them fresh).
    // Used by the LOGGED confirmation so it doesn't re-scan the log every frame.
    function cachedCount(kind as String) as Number {
        var v = Application.Storage.getValue("g_" + kind + "N");
        return (v == null) ? 0 : v as Number;
    }

    function cachedSum(kind as String) as Number {
        var v = Application.Storage.getValue("g_" + kind + "Oz");
        return (v == null) ? 0 : v as Number;
    }

    // Friendly label of the most recent entry's kind ("Pee-pee"/"Drink"), or null.
    function lastKindLabel() as String? {
        var list = entries();
        if (list.size() == 0) {
            return null;
        }
        return kindLabel(kindOf(list[list.size() - 1]));
    }

    // Local wall-clock as "YYYY-MM-DD HH:MM:SS".
    function localStr(moment as Time.Moment) as String {
        var i = Gregorian.info(moment, Time.FORMAT_SHORT);
        return i.year.format("%04d") + "-" + i.month.format("%02d") + "-" +
               i.day.format("%02d") + " " + i.hour.format("%02d") + ":" +
               i.min.format("%02d") + ":" + i.sec.format("%02d");
    }
}
