import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Stats page (opened from the "Stats" menu item). Two blocks — Pee-pee and
// Drink — each showing time since the last log, today's count, and today's oz.
// Computed on demand (not in the menu's animation loop), so it doesn't slow the
// menu; a slow timer keeps the elapsed clocks fresh while it's open.
class StatsView extends WatchUi.View {

    private var mTimer as Timer.Timer?;

    function initialize() {
        View.initialize();
    }

    function onShow() as Void {
        if (mTimer == null) {
            mTimer = new Timer.Timer();
        }
        mTimer.start(method(:onTick), 30000, true);
    }

    function onHide() as Void {
        if (mTimer != null) {
            mTimer.stop();
        }
    }

    function onTick() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Stats logo in the upper-right sub-display circle.
        drawMenuIcon(dc, :stats, 146, 30);

        // Pee-pee pushed below the logo so its whole row clears the circle.
        drawBlock(dc, "Pee-pee", "out", 64);
        drawBlock(dc, "Drink", "in", 120);
    }

    // One kind's block: name on top, then "HH:MM  Nx  Noz" beneath it (the stats
    // line sits below the sub-display circle so nothing is clipped).
    private function drawBlock(dc as Dc, label as String, kind as String, y as Number) as Void {
        dc.drawText(18, y, Graphics.FONT_SMALL, label,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        var line = LogStore.sinceStr(LogStore.lastEpoch(kind)) + "   " +
                   LogStore.todayCount(kind).format("%d") + "x   " +
                   LogStore.todaySum(kind).format("%d") + "oz";
        dc.drawText(20, y + 26, Graphics.FONT_TINY, line,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class StatsDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }
    // Read-only: BACK pops back to the menu (default BehaviorDelegate behavior).
}
