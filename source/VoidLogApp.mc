import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Single shared syncer instance, created at app start and reused for every
// push attempt (so its in-flight guard survives across screens). Created in
// onStart (not initialize) so the lightweight glance context doesn't pull it in.
var gSyncer as Syncer?;

class VoidLogApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    // NOTE: onStart/initialize also run in the glance's tiny context, so they
    // must not reference main-only classes (Syncer, the views) — that work goes
    // in getInitialView, which the glance never calls.
    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        if (gSyncer == null) {
            gSyncer = new Syncer();
        }
        // Trim the on-watch log back to a bounded size FIRST — a log that has
        // grown too big to load is what OOM-crashes logging — then opportunistically
        // push anything logged offline and refresh the cached totals the glance reads.
        LogStore.pruneStored_();
        gSyncer.start();
        LogStore.refreshGlanceStats();
        var v = new MainMenuView();
        return [v, new MainMenuDelegate(v)];
    }

    // Today's Pee-pee / Drink totals, shown in the glance carousel; pressing
    // START on it launches the app. The app's launcher icon (the drip-above-cup)
    // is shown by the system in the glance/app contexts.
    (:glance)
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new VoidGlanceView()];
    }
}
