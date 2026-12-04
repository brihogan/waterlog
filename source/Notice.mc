import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Brief centered message that auto-dismisses after ~1.4s (or on any press).
// Used for "Syncing...", "Already synced", "Nothing to undo".
class NoticeView extends WatchUi.View {

    private var mMsg as String;
    private var mTimer as Timer.Timer?;
    private var mDone as Boolean = false;

    function initialize(msg as String) {
        View.initialize();
        mMsg = msg;
    }

    function onShow() as Void {
        if (mTimer == null) {
            mTimer = new Timer.Timer();
        }
        mTimer.start(method(:popOnce), 1400, false);
    }

    // Pop exactly once, whether triggered by the timer or a button.
    function popOnce() as Void {
        if (mDone) {
            return;
        }
        mDone = true;
        if (mTimer != null) {
            mTimer.stop();
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(88, 88, Graphics.FONT_SMALL, mMsg,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class NoticeDelegate extends WatchUi.BehaviorDelegate {

    private var mView as NoticeView;

    function initialize(view as NoticeView) {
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
