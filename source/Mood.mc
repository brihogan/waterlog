import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// "Mood" picker: a vertical scale centered on Normal (the default). UP moves
// toward the better moods (Good, then Great), DOWN toward the worse (Tired, then
// Negative); START opens a confirm screen. Custom-drawn to match the Drink list —
// all five fit on screen, so "scrolling" just moves the highlight.
//   Great
//   Good
//   Normal    <- default
//   Tired
//   Negative
//
// Picking a mood opens a confirm screen: "Are you sure?" at the top (START logs
// the mood with no reason), then mood-appropriate reasons below — picking one
// logs the mood plus that reason (recorded in the Mood tab's Reason column).

// Reasons offered after a positive (Good/Great) or negative (Tired/Negative) mood.
var MOOD_POSITIVE_REASONS = [
    "Workout", "Friends or family", "Went for a walk", "Good sleep",
    "Productive day", "Got outside", "Ate well"
] as Array<String>;
var MOOD_NEGATIVE_REASONS = [
    "Sat around a lot", "Bad sleep", "Didn't push myself", "Stressed",
    "Poor diet", "Too much screen time"
] as Array<String>;

function moodReasonsFor(mood as String) as Array<String> {
    if (mood.equals("Good") || mood.equals("Great")) {
        return MOOD_POSITIVE_REASONS;
    }
    if (mood.equals("Tired") || mood.equals("Negative")) {
        return MOOD_NEGATIVE_REASONS;
    }
    return [] as Array<String>;        // Normal: confirm only
}

class MoodView extends WatchUi.View {

    // Top (better) -> bottom (worse).
    public const MOODS = ["Great", "Good", "Normal", "Tired", "Negative"] as Array<String>;
    private var mSel as Number = 2;        // Normal

    function initialize() {
        View.initialize();
    }

    // Clamp at the ends — it's a bounded scale, not a wrapping list.
    function move(delta as Number) as Void {
        mSel += delta;
        if (mSel < 0) {
            mSel = 0;
        }
        if (mSel >= MOODS.size()) {
            mSel = MOODS.size() - 1;
        }
        WatchUi.requestUpdate();
    }

    function selectedMood() as String {
        return MOODS[mSel];
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        // Smiley in the sub-display circle, "Mood" title to the left.
        drawMenuIcon(dc, :face, 146, 30);
        dc.drawText(26, 32, Graphics.FONT_SMALL, "Mood",
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Rows, the selection drawn as an inverse bar (matches the Drink list).
        var n = MOODS.size();
        for (var i = 0; i < n; i += 1) {
            var cy = 60 + i * 24;
            if (i == mSel) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(16, cy - 13, 144, 24, 4);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            }
            dc.drawText(34, cy, Graphics.FONT_SMALL, MOODS[i],
                        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}

class MoodDelegate extends WatchUi.BehaviorDelegate {

    private var mView as MoodView;

    function initialize(view as MoodView) {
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

    function onSelect() as Boolean {           // START -> confirm screen
        var mood = mView.selectedMood();
        WatchUi.pushView(buildMoodConfirm(mood), new MoodConfirmDelegate(mood), WatchUi.SLIDE_LEFT);
        return true;
    }
}

// Confirm screen for a chosen mood: "Are you sure?" logs it with no reason; the
// reasons below log the mood plus that reason.
function buildMoodConfirm(mood as String) as WatchUi.Menu2 {
    var m = new WatchUi.Menu2({ :title => mood });
    m.addItem(new WatchUi.MenuItem("Are you sure?", "log " + mood, :confirm, null));
    var reasons = moodReasonsFor(mood);
    for (var i = 0; i < reasons.size(); i += 1) {
        m.addItem(new WatchUi.MenuItem(reasons[i], null, :reason, null));
    }
    return m;
}

class MoodConfirmDelegate extends WatchUi.Menu2InputDelegate {

    private var mMood as String;

    function initialize(mood as String) {
        Menu2InputDelegate.initialize();
        mMood = mood;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :confirm) {
            logMoodReason(mMood, "");                       // log mood, no reason
        } else {
            logMoodReason(mMood, item.getLabel() as String); // log mood + reason
        }
    }
}

// Log a mood (with optional reason), queue a sync, show the LOGGED confirmation.
function logMoodReason(mood as String, reason as String) as Void {
    var e = LogStore.addMood(mood, reason);
    if (gSyncer != null) {
        gSyncer.start();
    }
    var lv = new LoggedView(mood, 0, "", LogStore.clockStr(e), "mood");
    WatchUi.switchToView(lv, new LoggedDelegate(lv), WatchUi.SLIDE_LEFT);
}
