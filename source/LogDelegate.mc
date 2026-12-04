import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Stepper input for the Pee-pee/Custom screen:
//   UP/DOWN tapped -> small step (+1 oz / +10 ml)
//   UP/DOWN held   -> big step   (+10 oz / +100 ml)
//   START          -> log        BACK -> menu
// Raw key events are used so the hold can be timed: the small step lands on
// press (instant feedback) and the remainder is added on release of a long
// press. UP-hold is consumed (onMenu no-op) so it never opens the system menu.
class LogDelegate extends WatchUi.BehaviorDelegate {

    private const HOLD_MS = 400;

    private var mView as LogView;
    private var mDownKey as Number = -1;
    private var mDownAt as Number = 0;

    function initialize(view as LogView) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    function onKeyPressed(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        if (k == WatchUi.KEY_UP) {
            mDownKey = k;
            mDownAt = System.getTimer();
            mView.bump(1, false);
            return true;
        }
        if (k == WatchUi.KEY_DOWN) {
            mDownKey = k;
            mDownAt = System.getTimer();
            mView.bump(-1, false);
            return true;
        }
        return false;   // START / BACK fall through to onSelect / onBack
    }

    function onKeyReleased(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        if (k == WatchUi.KEY_UP || k == WatchUi.KEY_DOWN) {
            if (k == mDownKey && (System.getTimer() - mDownAt) >= HOLD_MS) {
                mView.bump((k == WatchUi.KEY_UP) ? 1 : -1, true);
            }
            mDownKey = -1;
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        mView.logNow();
        return true;
    }

    function onMenu() as Boolean {
        return true;   // suppress the menu on UP-hold; we use the hold for +big
    }
}
