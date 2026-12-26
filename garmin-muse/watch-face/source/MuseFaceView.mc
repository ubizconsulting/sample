import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class MuseFaceView extends WatchUi.WatchFace {
    private var _sleeping as Boolean = false;

    function initialize() {
        WatchFace.initialize();
    }

    function onEnterSleep() as Void {
        _sleeping = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _sleeping = false;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var settings = System.getDeviceSettings();
        var clock = System.getClockTime();
        var hour = clock.hour;
        if (!settings.is24Hour) {
            hour = hour % 12 == 0 ? 12 : hour % 12;
        }
        var time = hour.format("%02d") + ":" + clock.min.format("%02d");
        var x = dc.getWidth() / 2;
        var y = dc.getHeight() / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        // AMOLED 상시 표시: 번인을 막기 위해 작은 시각만 매분 위치를 바꿔 그린다.
        if (_sleeping && settings has :requiresBurnInProtection && settings.requiresBurnInProtection) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y + (clock.min % 5 - 2) * 12, Graphics.FONT_LARGE, time, center);
            return;
        }

        var today = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, dc.getHeight() * 22 / 100, Graphics.FONT_SMALL, today.month + "/" + today.day, center);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, Graphics.FONT_NUMBER_HOT, time, center);

        var status = Application.Storage.getValue("status") as String?;
        var area = new WatchUi.TextArea({
            :text => status == null ? "Muse" : status,
            :color => Graphics.COLOR_BLUE,
            :font => [Graphics.FONT_TINY, Graphics.FONT_XTINY],
            :justification => Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER,
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => dc.getHeight() * 68 / 100,
            :width => dc.getWidth() * 64 / 100,
            :height => dc.getHeight() * 20 / 100
        });
        area.draw(dc);
    }
}
