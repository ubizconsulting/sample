import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// START 버튼이나 화면 탭으로 질문 목록을 연다.
class MuseDelegate extends WatchUi.BehaviorDelegate {
    private var _view as MuseView;

    function initialize(view as MuseView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        var menu = new WatchUi.Menu2({:title => "Muse"});
        var keys = ["Preset1", "Preset2", "Preset3"];
        for (var i = 0; i < keys.size(); i++) {
            var prompt = Application.Properties.getValue(keys[i]) as String;
            if (prompt.length() > 0) {
                menu.addItem(new WatchUi.MenuItem(prompt, null, prompt, null));
            }
        }
        WatchUi.pushView(menu, new PromptMenuDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }

    function onMenu() as Boolean {
        return onSelect();
    }

    function onBack() as Boolean {
        return _view.dismissResult();
    }
}

class PromptMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _view as MuseView;

    function initialize(view as MuseView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        _view.send(item.getId() as String);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
