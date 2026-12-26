import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

(:background)
class MuseFaceApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        // 5분은 Connect IQ가 허용하는 최소 간격이다.
        Background.registerForTemporalEvent(new Time.Duration(5 * 60));
        return [new MuseFaceView()];
    }

    function getServiceDelegate() {
        return [new StatusService()];
    }

    function onBackgroundData(data as Application.PersistableType) as Void {
        // 실패하면 null이 오므로 마지막 문구를 그대로 둔다.
        if (data instanceof String) {
            Application.Storage.setValue("status", data);
            WatchUi.requestUpdate();
        }
    }
}
