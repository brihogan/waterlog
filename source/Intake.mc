import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// "Drink" screen: a quick-pick list. Selecting any amount (or Custom) opens the
// stepper pre-filled at that value, so the user can nudge it and press START to
// save. "Other" opens a submenu of named beverages. Plain amounts log as Water.
//   Other
//   40 oz
//   14 oz
//   8 oz
//   Custom
class IntakeView extends WatchUi.View {

    // Quick-pick sizes in oz (rows 1..N). Row 0 is "Other", last row is "Custom".
    public const PRESETS = [40, 20, 8] as Array<Number>;

    private var mSel as Number = 0;

    function initialize() {
        View.initialize();
    }

    function rowCount() as Number {
        return PRESETS.size() + 2;          // Other + presets + Custom
    }

    function isOther() as Boolean {
        return mSel == 0;
    }

    function isCustom() as Boolean {
        return mSel == rowCount() - 1;
    }

    // Oz for a preset row (valid when 1 <= mSel <= PRESETS.size()).
    function presetOz() as Number {
        return PRESETS[mSel - 1];
    }

    function move(delta as Number) as Void {
        var n = rowCount();
        mSel = (mSel + delta + n) % n;
        WatchUi.requestUpdate();
    }

    private function rowLabel(i as Number) as String {
        if (i == 0) {
            return "Other";
        }
        if (i == rowCount() - 1) {
            return "Custom";
        }
        return PRESETS[i - 1].format("%d") + " oz";
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Larger "oz" in the sub-display circle.
        dc.drawText(146, 30, Graphics.FONT_LARGE, "oz",
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.drawText(26, 32, Graphics.FONT_SMALL, "Drink",
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Rows, left-aligned, the selection drawn as an inverse bar. Tightened
        // so all five fit below the sub-display cutout.
        var n = rowCount();
        for (var i = 0; i < n; i += 1) {
            var cy = 60 + i * 24;
            if (i == mSel) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(16, cy - 13, 144, 24, 4);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            }
            dc.drawText(34, cy, Graphics.FONT_SMALL, rowLabel(i),
                        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}

class IntakeDelegate extends WatchUi.BehaviorDelegate {

    private var mView as IntakeView;

    function initialize(view as IntakeView) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onPreviousPage() as Boolean {     // UP
        mView.move(-1);
        return true;
    }

    function onNextPage() as Boolean {         // DOWN
        mView.move(1);
        return true;
    }

    function onSelect() as Boolean {           // START
        // Every choice replaces (not stacks) the list, so logging returns
        // straight to the main menu like every other path.
        if (mView.isOther()) {
            WatchUi.switchToView(buildOtherMenu(), new OtherDelegate(), WatchUi.SLIDE_LEFT);
        } else if (mView.isCustom()) {
            openDrinkStepper(-1, "Water");     // -1 => last value
        } else {
            openDrinkStepper(mView.presetOz(), "Water");
        }
        return true;
    }
}

// "Other" beverage submenu. Core Power / Oikos / Dr. Pepper Zero log straight
// away at their listed size; Soda / Milk / Juice open the stepper pre-filled so
// the actual amount can be dialed in. All record the beverage name in the Sheet.
function buildOtherMenu() as WatchUi.Menu2 {
    var m = new WatchUi.Menu2({ :title => "Other" });
    m.addItem(new WatchUi.MenuItem("Core Power", "14 oz", :corepower, null));
    m.addItem(new WatchUi.MenuItem("Oikos", "7 oz", :oikos, null));
    m.addItem(new WatchUi.MenuItem("Dr. Pepper Zero", "12 oz", :drpepper, null));
    m.addItem(new WatchUi.MenuItem("Soda", "12 oz • adjust", :soda, null));
    m.addItem(new WatchUi.MenuItem("Milk", "8 oz • adjust", :milk, null));
    m.addItem(new WatchUi.MenuItem("Juice", "8 oz • adjust", :juice, null));
    return m;
}

class OtherDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :corepower) {
            logDrinkNow(14, "Core Power");
        } else if (id == :oikos) {
            logDrinkNow(7, "Oikos");
        } else if (id == :drpepper) {
            logDrinkNow(12, "Dr. Pepper Zero");
        } else if (id == :soda) {
            openDrinkStepper(12, "Soda");
        } else if (id == :milk) {
            openDrinkStepper(8, "Milk");
        } else if (id == :juice) {
            openDrinkStepper(8, "Juice");
        }
    }
}

// Log a Drink immediately at a fixed size, then show the confirmation.
function logDrinkNow(oz as Number, drink as String) as Void {
    var e = LogStore.add(oz, "in", 0, drink, -1);   // -1 = urgency N/A for drinks
    if (gSyncer != null) {
        gSyncer.start();
    }
    var lv = new LoggedView(LogStore.drinkLabel(drink), oz, "oz", LogStore.clockStr(e), "in");
    WatchUi.switchToView(lv, new LoggedDelegate(lv), WatchUi.SLIDE_LEFT);
}

// Open the stepper pre-filled (startOz, or -1 for the last value), tagged with
// the given beverage name so START records it.
function openDrinkStepper(startOz as Number, drink as String) as Void {
    var lv = new LogView("in", startOz, drink);
    WatchUi.switchToView(lv, new LogDelegate(lv), WatchUi.SLIDE_LEFT);
}
