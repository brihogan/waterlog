import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Manual stepper screen — the "Pee-pee" (out) home and the "Drink -> Custom"
// entry. White-on-black, built-in fonts only (1-bpp monochrome MIP). Pee-pee
// can be entered in oz or ml (Settings); ml is converted to oz when stored, so
// the Sheet column stays oz. Drink/Custom are always oz.
class LogView extends WatchUi.View {

    private const MIN = 0;
    private const DEFAULT_OUT_OZ = 5;    // Pee-pee always opens here (150 ml in ml mode)

    private var mKind as String;     // "out" or "in"
    private var mUnit as String;     // "oz" or "ml"
    private var mDrink as String;    // beverage name for "in" ("" for "out")
    private var mSmall as Number;    // step when a button is tapped
    private var mBig as Number;      // step when a button is held
    private var mMax as Number;
    private var mVal as Number;      // displayed value, in mUnit

    // `startOz` pre-fills the value (a Drink preset / Other amount); pass -1 to
    // use the default (Pee-pee = 10, Custom = last value). `drink` is the
    // beverage name for "in" entries ("" for Pee-pee).
    function initialize(kind as String, startOz as Number, drink as String) {
        View.initialize();
        mKind = kind;
        mDrink = drink;
        mUnit = kind.equals("out") ? LogStore.ppUnit() : "oz";
        if (mUnit.equals("ml")) {
            // Pee-pee in ml: always open at the default (~5 oz = 150 ml), snapped to tens.
            mSmall = 10;
            mBig = 100;
            mMax = 2000;
            mVal = (LogStore.ozToMl(DEFAULT_OUT_OZ) + 5) / 10 * 10;
        } else {
            mSmall = 1;
            mBig = 10;
            mMax = 64;
            if (startOz >= 0) {
                mVal = startOz;                  // preset / Other amount
            } else {
                // Pee-pee always opens at the 5 oz default; Custom remembers
                // its last value.
                mVal = kind.equals("out") ? DEFAULT_OUT_OZ : LogStore.lastOz(kind);
            }
            if (mVal > mMax) { mVal = mMax; }
        }
    }

    // Tapped = small step; held = big step. The delegate applies the small step
    // on press (instant feedback) and calls this with holdExtra=true on release
    // of a long press to add the remainder (big - small).
    function bump(dir as Number, holdExtra as Boolean) as Void {
        var amt = holdExtra ? (mBig - mSmall) : mSmall;
        mVal += dir * amt;
        if (mVal < MIN) { mVal = MIN; }
        if (mVal > mMax) { mVal = mMax; }
        WatchUi.requestUpdate();
    }

    function logNow() as Void {
        // Local "oz" is a whole number for on-watch display; for ml entries we
        // also keep the raw ml so the Sheet can store a precise 2-decimal oz.
        var ozVal = mVal;
        var mlRaw = 0;
        if (mUnit.equals("ml")) {
            mlRaw = mVal;
            ozVal = LogStore.mlToOz(mVal);
        }
        if (mKind.equals("out")) {
            // Pee-pee: hand off to the urgency screen, which logs the entry.
            var uv = new UrgencyView(ozVal, mlRaw);
            WatchUi.pushView(uv, new UrgencyDelegate(uv), WatchUi.SLIDE_LEFT);
            return;
        }
        // Drink: log directly (no urgency).
        var e = LogStore.add(ozVal, mKind, mlRaw, mDrink, -1);
        if (gSyncer != null) {
            gSyncer.start();
        }
        // Confirmation shows what was entered (value + unit); the label is the
        // beverage name (e.g. "Water", "Soda", "Core Power").
        var lv = new LoggedView(LogStore.drinkLabel(mDrink), mVal, mUnit, LogStore.clockStr(e), mKind);
        WatchUi.switchToView(lv, new LoggedDelegate(lv), WatchUi.SLIDE_LEFT);
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Bigger unit ("oz"/"ml") in the sub-display circle.
        dc.drawText(146, 30, Graphics.FONT_LARGE, mUnit,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Label, top-left.
        dc.drawText(20, 26, Graphics.FONT_TINY, LogStore.kindLabel(mKind),
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Up/down chevrons stacked close together on the far left (kept out of
        // the way so the number can be as large as possible).
        drawChevron(dc, 14, 94, true);
        drawChevron(dc, 14, 118, false);

        // Big number, centered — FONT_NUMBER_THAI_HOT, the largest built-in
        // number font (fits 64 oz and ~3-digit ml). Only 4-digit ml (1000+)
        // shrinks one notch so it still fits the width.
        var numStr = mVal.format("%d");
        var nf = Graphics.FONT_NUMBER_THAI_HOT;
        if (numStr.length() >= 4) {
            nf = Graphics.FONT_NUMBER_HOT;
        }
        dc.drawText(92, 104, nf, numStr,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Hint (centered so the left edge isn't clipped by the octagon corner,
        // and lifted off the bottom so the "g" descender isn't clipped) + a
        // "*N" badge for entries still waiting to sync. Pee-pee advances to the
        // urgency screen ("next"); Drink logs directly.
        var hint = mKind.equals("out") ? "START = next" : "START = log";
        var pend = LogStore.pendingCount();
        if (pend > 0) {
            hint = hint + "   *" + pend.format("%d");
        }
        dc.drawText(88, 158, Graphics.FONT_XTINY, hint,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
