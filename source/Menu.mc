import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Home menu, custom-drawn so the focused item's icon can render inside the
// upper-right sub-display circle. UP/DOWN move the selection, START runs it,
// BACK exits the app.
class MainMenuView extends WatchUi.View {

    // [label, action symbol, icon symbol]
    private var mItems as Array<Array>;
    private var mSel as Number = 0;
    private var mAnimOffset as Number = 0;      // pixels; non-zero while sliding
    private var mAnimTimer as Timer.Timer?;
    private const STEP = 56;                     // uniform slot spacing
    private const CENTER_Y = 88;

    function initialize() {
        View.initialize();
        // "Stats" sits last so it wraps to just above Pee-pee on open.
        mItems = [
            ["Pee-pee", :voidout, :drop],
            ["Drink", :intake, :cup],
            ["Mood", :mood, :face],
            ["Event", :event, :flag],
            ["Undo last", :undo, :undo],
            ["History", :history, :clock],
            ["Sync", :sync, :sync],
            ["Settings", :settings, :gear],
            ["Clear", :clear, :trash],
            ["Stats", :stats, :stats]
        ];
    }

    function move(delta as Number) as Void {
        var n = mItems.size();
        mSel = (mSel + delta + n) % n;
        // The new content starts shifted a full slot in the travel direction
        // and eases back to 0, so the list appears to slide.
        mAnimOffset = delta * STEP;
        if (mAnimTimer == null) {
            mAnimTimer = new Timer.Timer();
        }
        mAnimTimer.stop();
        mAnimTimer.start(method(:onAnimTick), 30, true);
        WatchUi.requestUpdate();
    }

    function onAnimTick() as Void {
        mAnimOffset = (mAnimOffset * 0.5).toNumber();   // ease-out toward 0
        if (mAnimOffset > -2 && mAnimOffset < 2) {
            mAnimOffset = 0;
            if (mAnimTimer != null) {
                mAnimTimer.stop();
            }
        }
        WatchUi.requestUpdate();
    }

    function selectedId() as Symbol {
        return mItems[mSel][1] as Symbol;
    }

    // Glance-style carousel: the selected item sits centered with a white marker
    // on the left and (for Pee-pee/Drink/Undo) a stats subtitle snug beneath it;
    // neighbours sit above/below and slide when navigating. Five slots (two off
    // screen) give the list something to slide in from. The selected item's icon
    // renders in the upper-right sub-display circle.
    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var n = mItems.size();
        var off = mAnimOffset;

        for (var k = 0; k < 5; k += 1) {
            var idx = (mSel + (k - 2) + n) % n;
            var sy = CENTER_Y + (k - 2) * STEP + off;
            if (sy < -40 || sy > 210) {
                continue;
            }
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            if (k == 2) {
                var sub = subtitleFor(mItems[idx][1] as Symbol);
                if (sub != null) {
                    dc.fillRoundedRectangle(6, sy - 20, 6, 56, 3);
                } else {
                    dc.fillRoundedRectangle(6, sy - 19, 6, 38, 3);
                }
                dc.drawText(26, sy, Graphics.FONT_LARGE, mItems[idx][0] as String,
                            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
                if (sub != null) {
                    dc.drawText(28, sy + 23, Graphics.FONT_TINY, sub,
                                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
                }
            } else {
                dc.drawText(26, sy, Graphics.FONT_LARGE, mItems[idx][0] as String,
                            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        }

        // Mask the sub-display area so sliding labels never bleed into it, then
        // draw the selected item's icon on top.
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRectangle(108, 0, 68, 62);
        drawMenuIcon(dc, mItems[mSel][2] as Symbol, 146, 30);
    }

    // Subtitle for the selected item: the last logged kind for Undo. (Pee-pee/
    // Drink daily totals live on the glance now — computing them here slowed the
    // menu/animation down.) Null for items without a subtitle.
    private function subtitleFor(id as Symbol) as String? {
        if (id == :undo) {
            var lk = LogStore.lastKindLabel();
            return (lk == null) ? "(nothing yet)" : "[" + lk + "]";
        }
        return null;
    }
}

class MainMenuDelegate extends WatchUi.BehaviorDelegate {

    private var mView as MainMenuView;

    function initialize(view as MainMenuView) {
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
        dispatch(mView.selectedId());
        return true;
    }

    private function dispatch(id as Symbol) as Void {
        if (id == :voidout) {
            var v = new LogView("out", -1, "");
            WatchUi.pushView(v, new LogDelegate(v), WatchUi.SLIDE_LEFT);
        } else if (id == :intake) {
            var v = new IntakeView();
            WatchUi.pushView(v, new IntakeDelegate(v), WatchUi.SLIDE_LEFT);
        } else if (id == :mood) {
            var mv = new MoodView();
            WatchUi.pushView(mv, new MoodDelegate(mv), WatchUi.SLIDE_LEFT);
        } else if (id == :event) {
            WatchUi.pushView(buildEventMenu(), new EventDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :undo) {
            var summary = LogStore.lastEntrySummary();
            if (summary == null) {
                showNotice("Nothing to undo");
            } else {
                WatchUi.pushView(new WatchUi.Confirmation("Undo " + summary + "?"),
                                 new UndoConfirmDelegate(), WatchUi.SLIDE_UP);
            }
        } else if (id == :history) {
            WatchUi.pushView(buildHistoryMenu(), new HistoryDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :sync) {
            if (LogStore.pendingCount() == 0) {
                showNotice("Already synced");
            } else {
                if (gSyncer != null) {
                    gSyncer.start();
                }
                showNotice("Syncing...");
            }
        } else if (id == :settings) {
            WatchUi.pushView(buildSettingsMenu(), new SettingsDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :stats) {
            WatchUi.pushView(new StatsView(), new StatsDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :clear) {
            WatchUi.pushView(new WatchUi.Confirmation("Delete ALL entries?"),
                             new ClearConfirmDelegate(), WatchUi.SLIDE_UP);
        }
    }

    private function showNotice(msg as String) as Void {
        var nv = new NoticeView(msg);
        WatchUi.pushView(nv, new NoticeDelegate(nv), WatchUi.SLIDE_UP);
    }
}

class UndoConfirmDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() {
        ConfirmationDelegate.initialize();
    }
    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            var removed = LogStore.removeLast();
            if (removed != null) {
                // Also remove its row from the Sheet (idempotent server-side).
                LogStore.queueDelete(removed);
                if (gSyncer != null) {
                    gSyncer.start();
                }
            }
            WatchUi.requestUpdate();
        }
        return true;
    }
}

class ClearConfirmDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() {
        ConfirmationDelegate.initialize();
    }
    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            LogStore.clearAll();
            WatchUi.requestUpdate();
        }
        return true;
    }
}

// Settings: a toggle for Pee-pee units (off = oz, on = ml). ml entries are
// converted to oz when stored, so the Sheet column stays oz.
function buildSettingsMenu() as WatchUi.Menu2 {
    var m = new WatchUi.Menu2({ :title => "Settings" });
    m.addItem(new WatchUi.ToggleMenuItem("Pee-pee in ml", "off = oz", :ppml,
                                         LogStore.ppUnit().equals("ml"), null));
    return m;
}

class SettingsDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :ppml) {
            var on = (item as WatchUi.ToggleMenuItem).isEnabled();
            LogStore.setPpUnit(on ? "ml" : "oz");
        }
    }
}
