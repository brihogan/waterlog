import Toybox.Lang;
import Toybox.WatchUi;

// Read-only list of logged entries, newest first (capped at the most recent 50).
// Each row: "<oz> oz  OUT/IN" with a "MM-DD HH:MM" sub-label.
function buildHistoryMenu() as WatchUi.Menu2 {
    var m = new WatchUi.Menu2({ :title => "History" });
    var list = LogStore.entries();
    var n = list.size();
    if (n == 0) {
        m.addItem(new WatchUi.MenuItem("(no entries yet)", null, :none, null));
        return m;
    }
    var floorIdx = n - 50;
    if (floorIdx < 0) {
        floorIdx = 0;
    }
    for (var i = n - 1; i >= floorIdx; i -= 1) {
        var e = list[i];
        var label;
        if (LogStore.isTagged(LogStore.kindOf(e))) {
            label = LogStore.entryLabel(e);            // event/mood name, no volume
        } else {
            var oz = e["oz"];
            var ozs = (oz == null) ? "?" : (oz as Number).format("%d");
            label = ozs + " oz   " + LogStore.entryLabel(e);
        }
        m.addItem(new WatchUi.MenuItem(label, LogStore.shortStamp(e), :entry, null));
    }
    return m;
}

class HistoryDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }
    // Read-only: selecting a row does nothing; BACK returns to the main menu.
    function onSelect(item as WatchUi.MenuItem) as Void {
    }
}
