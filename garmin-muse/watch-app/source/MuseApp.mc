import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class MuseApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        var view = new MuseView();
        return [view, new MuseDelegate(view)];
    }
}
