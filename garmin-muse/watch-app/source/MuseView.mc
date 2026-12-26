import Toybox.Application;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// 대기 중과 작업 중에는 강아지 애니메이션을, 답변이 오면 글을 보여 준다.
// 질문을 중계 서버에 보내고, 화면이 떠 있는 동안 답변을 확인한다.
// 답변 전에 앱을 닫아도 요청 id가 남아 다음에 열 때 이어서 확인한다.
class MuseView extends WatchUi.View {
    enum Mode {
        MODE_IDLE,
        MODE_WORKING,
        MODE_RESULT
    }

    private const IDLE_TEXT = "START를 눌러 질문하세요";
    private const WORKING_TEXT = "Muse가 작업 중...";
    private const FRAME_MS = 250;
    private const POLL_MS = 10000;
    private const MAX_POLLS = 30; // 배터리를 위해 5분 뒤 멈춘다.

    private var _mode as Mode = MODE_IDLE;
    private var _message as String = IDLE_TEXT;
    private var _visible as Boolean = false;
    private var _frameTimer as Timer.Timer = new Timer.Timer();
    private var _step as Number = 0;
    private var _pendingId as String?;
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _polls as Number = 0;

    function initialize() {
        View.initialize();
        _pendingId = Application.Storage.getValue("pendingId") as String?;
    }

    function onShow() as Void {
        _visible = true;
        if (_pendingId != null) {
            show(MODE_WORKING, WORKING_TEXT);
            startPolling();
        } else {
            show(_mode, _message);
        }
    }

    function onHide() as Void {
        _visible = false;
        _timer.stop();
        _frameTimer.stop();
    }

    // 답변을 보고 있었다면 대기 화면으로 돌아간다.
    function dismissResult() as Boolean {
        if (_mode != MODE_RESULT) {
            return false;
        }
        show(MODE_IDLE, IDLE_TEXT);
        return true;
    }

    function nextFrame() as Void {
        _step++;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        if (_mode == MODE_RESULT) {
            // 원형 화면에서 글자가 잘리지 않도록 가운데 70%만 쓴다.
            drawText(dc, 15, 70, 70, [Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY]);
            return;
        }
        // 메모리를 아끼려고 지금 그릴 프레임 하나만 불러온다.
        var frame = WatchUi.loadResource(currentFrame()) as WatchUi.BitmapResource;
        dc.drawBitmap((dc.getWidth() - frame.getWidth()) / 2, dc.getHeight() * 2 / 100, frame);
        drawText(dc, 75, 60, 17, [Graphics.FONT_TINY, Graphics.FONT_XTINY]);
    }

    // 끝에서 처음으로 건너뛰지 않도록 앞뒤로 왕복 재생한다.
    private function currentFrame() as ResourceId {
        var frames = _mode == MODE_WORKING ? Frames.WORKING : Frames.IDLE;
        var last = frames.size() - 1;
        var index = _step % (last * 2);
        return frames[index <= last ? index : last * 2 - index];
    }

    // 위치와 크기는 화면에 대한 백분율이다.
    private function drawText(dc as Graphics.Dc, top as Number, width as Number, height as Number, fonts as Array<Graphics.FontDefinition>) as Void {
        var area = new WatchUi.TextArea({
            :text => _message,
            :color => Graphics.COLOR_WHITE,
            :font => fonts,
            :justification => Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER,
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => dc.getHeight() * top / 100,
            :width => dc.getWidth() * width / 100,
            :height => dc.getHeight() * height / 100
        });
        area.draw(dc);
    }

    function send(prompt as String) as Void {
        _timer.stop();
        setPending(null);
        show(MODE_WORKING, "보내는 중...");
        request("/watch/requests", {"text" => prompt}, Communications.HTTP_REQUEST_METHOD_POST, method(:onSent));
    }

    function onSent(code as Number, data as Dictionary or String or Null) as Void {
        if (code == 200 && data instanceof Dictionary) {
            setPending(data["id"] as String);
            show(MODE_WORKING, WORKING_TEXT);
            // 화면이 가려져 있으면 onShow에서 시작한다.
            if (_visible) {
                startPolling();
            }
        } else {
            show(MODE_IDLE, errorText(code));
        }
    }

    function poll() as Void {
        if (_pendingId == null) {
            _timer.stop();
            return;
        }
        _polls++;
        if (_polls > MAX_POLLS) {
            _timer.stop();
            show(MODE_IDLE, "나중에 다시 확인하세요");
            return;
        }
        request("/watch/requests/" + _pendingId, null, Communications.HTTP_REQUEST_METHOD_GET, method(:onPolled));
    }

    function onPolled(code as Number, data as Dictionary or String or Null) as Void {
        if (_pendingId == null) {
            return;
        }
        if (code == 200 && data instanceof Dictionary) {
            // 새 질문을 보낸 뒤 도착한 이전 질문의 응답은 무시한다.
            if (_pendingId.equals(data["id"]) && "done".equals(data["status"])) {
                finish(MODE_RESULT, data["answer"] as String);
            }
        } else if (code == 404) {
            finish(MODE_IDLE, "요청이 만료됐어요");
        } else if (code == 401) {
            _timer.stop();
            show(MODE_IDLE, errorText(code));
        }
        // 그 밖의 오류는 일시적인 연결 문제로 보고 다음 확인 때 다시 시도한다.
    }

    private function startPolling() as Void {
        _timer.stop();
        _polls = 0;
        _timer.start(method(:poll), POLL_MS, true);
        poll();
    }

    private function finish(mode as Mode, message as String) as Void {
        _timer.stop();
        setPending(null);
        show(mode, message);
    }

    private function setPending(id as String?) as Void {
        _pendingId = id;
        if (id == null) {
            Application.Storage.deleteValue("pendingId");
        } else {
            Application.Storage.setValue("pendingId", id);
        }
    }

    private function show(mode as Mode, message as String) as Void {
        if (_mode != mode) {
            _step = 0;
        }
        _mode = mode;
        _message = message;
        _frameTimer.stop();
        if (_visible && mode != MODE_RESULT) {
            _frameTimer.start(method(:nextFrame), FRAME_MS, true);
        }
        WatchUi.requestUpdate();
    }

    private function errorText(code as Number) as String {
        if (code == 401) {
            return "토큰을 확인하세요";
        }
        if (code == Communications.BLE_CONNECTION_UNAVAILABLE) {
            return "폰 연결을 확인하세요";
        }
        return "연결 오류 (" + code + ")";
    }

    private function request(path as String, params as Dictionary?, httpMethod as Communications.HttpRequestMethod, callback as Method) as Void {
        var url = (Application.Properties.getValue("RelayUrl") as String) + path;
        Communications.makeWebRequest(url, params, {
            :method => httpMethod,
            :headers => {
                "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON,
                "Authorization" => "Bearer " + Application.Properties.getValue("WatchToken")
            },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }
}
