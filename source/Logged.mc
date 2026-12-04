import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// Full-screen confirmation shown right after logging:
//     LOGGED
//     Pee-pee               <- the kind label (or "Drink")
//     10oz                  <- the amount, large
//     4:32PM                <- the time
// All centered; shows for 2s (or until a press), then exits the app back to the
// watch face — logging is the end of a session, so there's nothing more to do.
class LoggedView extends WatchUi.View {

    private var mLabel as String;
    private var mVal as Number;
    private var mUnit as String;
    private var mTime as String;
    private var mKind as String;          // "out"/"in" — for today's running totals
    private var mTimer as Timer.Timer?;
    private var mDone as Boolean = false;

    function initialize(label as String, value as Number, unit as String, timeStr as String, kind as String) {
        View.initialize();
        mLabel = label;
        mVal = value;
        mUnit = unit;
        mTime = timeStr;
        mKind = kind;
    }

    function onShow() as Void {
        if (mTimer == null) {
            mTimer = new Timer.Timer();
        }
        mTimer.start(method(:popOnce), 2000, false);
    }

    // Dismiss exactly once, whether triggered by the timer or a button: exit the
    // app so the watch returns to the watch face.
    function popOnce() as Void {
        if (mDone) {
            return;
        }
        mDone = true;
        if (mTimer != null) {
            mTimer.stop();
        }
        System.exit();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        // Checkmark in the upper-right sub-display circle.
        drawMenuIcon(dc, :check, 146, 30);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Left-aligned, like the menu items.
        var x = 26;
        dc.drawText(x, 40, Graphics.FONT_TINY, "LOGGED",
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        // Long beverage names (e.g. "Dr. Pepper Zero") drop a font size to fit.
        var lf = (mLabel.length() > 11) ? Graphics.FONT_TINY : Graphics.FONT_SMALL;
        dc.drawText(x, 72, lf, mLabel,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        // Tagged entries (event/mood) have no amount or running total — just show
        // the time and stop.
        if (LogStore.isTagged(mKind)) {
            dc.drawText(x, 116, Graphics.FONT_SMALL, mTime,
                        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        // Amount: big number with a smaller unit beside it.
        var numStr = mVal.format("%d");
        dc.drawText(x, 116, Graphics.FONT_NUMBER_MEDIUM, numStr,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        var nw = dc.getTextDimensions(numStr, Graphics.FONT_NUMBER_MEDIUM)[0];
        dc.drawText(x + nw + 5, 126, Graphics.FONT_SMALL, mUnit,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x, 160, Graphics.FONT_SMALL, mTime,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Today's running totals for this kind, tucked in the lower-right.
        var rx = 164;
        dc.drawText(rx, 104, Graphics.FONT_XTINY, "today",
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        // Cached reads (no full-log scan); this runs every frame for ~2s.
        dc.drawText(rx, 127, Graphics.FONT_TINY, LogStore.cachedCount(mKind).format("%d") + "x",
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(rx, 149, Graphics.FONT_TINY, LogStore.cachedSum(mKind).format("%d") + "oz",
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class LoggedDelegate extends WatchUi.BehaviorDelegate {

    private var mView as LoggedView;

    function initialize(view as LoggedView) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onBack() as Boolean {
        mView.popOnce();
        return true;
    }

    function onSelect() as Boolean {
        mView.popOnce();
        return true;
    }
}
