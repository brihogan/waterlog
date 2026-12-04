import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.WatchUi;

// Pushes not-yet-synced entries to the Google Apps Script web app as one JSON
// POST. Only flips the local "synced" flags on an HTTP 200, so a failed push
// (no phone, no internet, bad URL) just leaves everything pending to retry.
class Syncer {

    private var mBatch as Array<Dictionary>?;
    private var mDeletes as Array<Dictionary>?;

    function initialize() {
        mBatch = null;
        mDeletes = null;
    }

    // The endpoint, preferring the user-editable Garmin Connect setting and
    // falling back to the compiled-in default in Config.mc.
    private function resolvedUrl() as String {
        var u = Application.Properties.getValue("syncUrl");
        if (u != null && !(u as String).equals("")) {
            return u as String;
        }
        return Config.SYNC_URL;
    }

    function start() as Void {
        if (mBatch != null) {
            return;                       // a push is already in flight
        }
        var url = resolvedUrl();
        if (url == null || url.equals("")) {
            return;                       // not configured yet
        }
        var batch = LogStore.pending();
        var dels = LogStore.deletePending();
        if (batch.size() == 0 && dels.size() == 0) {
            return;
        }
        mBatch = batch;          // non-null marks a push in flight (even if empty)
        mDeletes = dels;

        var payload = [] as Array<Dictionary>;
        for (var i = 0; i < batch.size(); i += 1) {
            var ml = batch[i]["ml"];
            var drink = batch[i]["drink"];
            var urg = batch[i]["urgency"];
            var ev = batch[i]["event"];
            var md = batch[i]["mood"];
            var rsn = batch[i]["reason"];
            payload.add({
                "t" => batch[i]["t"],
                "oz" => batch[i]["oz"],
                "ml" => (ml == null) ? 0 : ml,   // raw ml -> Sheet does the precise oz
                "drink" => (drink == null) ? "" : drink,   // beverage name (In tab)
                "urgency" => (urg == null) ? -1 : urg,     // 0-3 urgency (Out tab)
                "event" => (ev == null) ? "" : ev,         // event name (Events tab)
                "mood" => (md == null) ? "" : md,          // mood name (Mood tab)
                "reason" => (rsn == null) ? "" : rsn,      // mood reason (Mood tab)
                "local" => batch[i]["local"],
                "kind" => LogStore.kindOf(batch[i])
            });
        }

        // Queued undo deletions: {t, kind} the Sheet should remove by epoch.
        var delPayload = [] as Array<Dictionary>;
        for (var i = 0; i < dels.size(); i += 1) {
            delPayload.add({ "t" => dels[i]["t"], "kind" => dels[i]["kind"] });
        }

        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => { "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(url, { "entries" => payload, "deletes" => delPayload }, options, method(:onResponse));
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        // Apps Script returns its result via a 302 redirect to googleusercontent;
        // both a followed 200 and the bare 302 mean the POST reached doPost and
        // the rows were appended, so either is success. A failed request (no
        // phone/internet) returns a negative code, leaving entries pending to
        // retry. The endpoint de-dupes by timestamp, so a retry never duplicates.
        if (code == 200 || code == 302) {
            LogStore.markSynced(mBatch);
            LogStore.clearDeletes(mDeletes);
        }
        mBatch = null;
        mDeletes = null;
        WatchUi.requestUpdate();
    }
}
