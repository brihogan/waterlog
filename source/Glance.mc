import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Glance card: today's Pee-pee and Drink totals (count + oz). Reads the small
// cached keys written by LogStore.refreshGlanceStats() so it stays within the
// glance's tight memory budget. Pressing START on the glance launches the app.
(:glance)
class VoidGlanceView extends WatchUi.GlanceView {

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Today's oz totals (only trusted if cached for the current local day);
        // the "time since last log" is independent of the day rollover.
        var outOz = 0, inOz = 0;
        var now = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var today = now.year.format("%04d") + "-" + now.month.format("%02d") +
                    "-" + now.day.format("%02d");
        var day = Application.Storage.getValue("g_day");
        if (day != null && (day as String).equals(today)) {
            outOz = num(Application.Storage.getValue("g_outOz"));
            inOz = num(Application.Storage.getValue("g_inOz"));
        }
        var outSince = since(num(Application.Storage.getValue("g_outLast")));
        var inSince = since(num(Application.Storage.getValue("g_inLast")));

        var h = dc.getHeight();
        dc.drawText(6, h / 3, Graphics.FONT_GLANCE,
                    "Pee-pee " + outSince + " " + outOz.format("%d") + "oz",
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(6, (2 * h) / 3, Graphics.FONT_GLANCE,
                    "Drink " + inSince + " " + inOz.format("%d") + "oz",
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function num(v as Application.PropertyValueType) as Number {
        if (v == null) {
            return 0;
        }
        return v as Number;
    }

    // Time since epoch `t` as "H:MM" (e.g. "4:58"); "--" if no log yet. Minutes
    // are truncated, not rounded, so the value counts up like a stopwatch. Capped
    // at "99:59" to keep the line clear of the sub-display circle on the right.
    private function since(t as Number) as String {
        if (t <= 0) {
            return "--";
        }
        var d = Time.now().value() - t;
        if (d < 0) {
            d = 0;
        }
        var hh = d / 3600;
        var mm = (d % 3600) / 60;
        if (hh > 99) {
            hh = 99;
            mm = 59;
        }
        return hh.format("%d") + ":" + mm.format("%02d");
    }
}
