import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Second step of a Pee-pee log: rate the urgency 0-3 (default 2), then START
// logs the entry (amount carried over from the previous screen + this urgency).
// Mirrors the amount screen — chevrons on the left, a big number, plus a single
// word describing the level. An "!" icon sits in the sub-display circle.
class UrgencyView extends WatchUi.View {

    private const MIN = 0;
    private const MAX = 3;
    private const DEFAULT = 2;
    // One word per level (0..3); maps to the user's scenarios. Easy to retune.
    private const WORDS = ["Routine", "Precaution", "Urgent", "Desperate"] as Array<String>;

    private var mOz as Number;     // pee-pee amount in oz (to log)
    private var mMl as Number;     // raw ml (0 if entered in oz)
    private var mVal as Number;    // urgency 0-3

    function initialize(oz as Number, ml as Number) {
        View.initialize();
        mOz = oz;
        mMl = ml;
        mVal = DEFAULT;
    }

    function bump(dir as Number) as Void {
        mVal += dir;
        if (mVal < MIN) { mVal = MIN; }
        if (mVal > MAX) { mVal = MAX; }
        WatchUi.requestUpdate();
    }

    function logNow() as Void {
        var e = LogStore.add(mOz, "out", mMl, "", mVal);
        if (gSyncer != null) {
            gSyncer.start();
        }
        // Confirmation shows the entered amount (ml if entered in ml, else oz).
        var unit = (mMl > 0) ? "ml" : "oz";
        var amt = (mMl > 0) ? mMl : mOz;
        var lv = new LoggedView(LogStore.kindLabel("out"), amt, unit, LogStore.clockStr(e), "out");
        WatchUi.switchToView(lv, new LoggedDelegate(lv), WatchUi.SLIDE_LEFT);
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // "!" urgency icon in the sub-display circle.
        drawMenuIcon(dc, :bang, 146, 30);

        // Label, top-left.
        dc.drawText(20, 26, Graphics.FONT_TINY, "Urgency",
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Up/down chevrons stacked on the far left (as on the amount screen).
        drawChevron(dc, 14, 94, true);
        drawChevron(dc, 14, 118, false);

        // Big number, as large as the oz number on the amount screen.
        dc.drawText(92, 86, Graphics.FONT_NUMBER_THAI_HOT, mVal.format("%d"),
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // The single-word descriptor beneath the number.
        dc.drawText(92, 134, Graphics.FONT_SMALL, WORDS[mVal],
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.drawText(88, 160, Graphics.FONT_XTINY, "START = log",
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class UrgencyDelegate extends WatchUi.BehaviorDelegate {

    private var mView as UrgencyView;

    function initialize(view as UrgencyView) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() as Boolean {     // UP
        mView.bump(1);
        return true;
    }

    function onNextPage() as Boolean {         // DOWN
        mView.bump(-1);
        return true;
    }

    function onSelect() as Boolean {           // START
        mView.logNow();
        return true;
    }

    function onMenu() as Boolean {             // suppress the UP-hold system menu
        return true;
    }
}
