import Toybox.Lang;
import Toybox.WatchUi;

// "Event" submenu: timestamped life events (no volume) logged to the Sheet's
// Events tab. Mirrors the Drink "Other" submenu pattern — pick one and it logs
// immediately, then shows the LOGGED confirmation and exits.
//   Legs raised
//   Ate dinner
//   Reclined in bed
//   Going to sleep
//   Woke up
function buildEventMenu() as WatchUi.Menu2 {
    var m = new WatchUi.Menu2({ :title => "Event" });
    m.addItem(new WatchUi.MenuItem("Legs raised", null, :ev_legs, null));
    m.addItem(new WatchUi.MenuItem("Ate dinner", null, :ev_dinner, null));
    m.addItem(new WatchUi.MenuItem("Reclined in bed", null, :ev_reclined, null));
    m.addItem(new WatchUi.MenuItem("Going to sleep", null, :ev_sleep, null));
    m.addItem(new WatchUi.MenuItem("Woke up", null, :ev_woke, null));
    return m;
}

class EventDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        var name = null;
        if (id == :ev_legs) {
            name = "Legs raised";
        } else if (id == :ev_dinner) {
            name = "Ate dinner";
        } else if (id == :ev_reclined) {
            name = "Reclined in bed";
        } else if (id == :ev_sleep) {
            name = "Going to sleep";
        } else if (id == :ev_woke) {
            name = "Woke up";
        }
        if (name != null) {
            logEventNow(name as String);
        }
    }
}

// Log an event now, queue a sync, and show the LOGGED confirmation (no amount).
function logEventNow(name as String) as Void {
    var e = LogStore.addEvent(name);
    if (gSyncer != null) {
        gSyncer.start();
    }
    var lv = new LoggedView(name, 0, "", LogStore.clockStr(e), "event");
    WatchUi.switchToView(lv, new LoggedDelegate(lv), WatchUi.SLIDE_LEFT);
}
