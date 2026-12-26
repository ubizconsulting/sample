import Toybox.Application;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// 질문을 중계 서버에 보내고, 화면이 떠 있는 동안 답변을 확인한다.
// 답변 전에 앱을 닫아도 요청 id가 남아 다음에 열 때 이어서 확인한다.
class MuseView extends WatchUi.View {
    private const POLL_MS = 10000;
    private const MAX_POLLS = 30; // 배터리를 위해 5분 뒤 멈춘다.

    private var _message as String = "START를 눌러\n질문하세요";
    private var _pendingId as String?;
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _polls as Number = 0;

    function initialize() {
        View.initialize();
        _pendingId = Application.Storage.getValue("pendingId") as String?;
        var answer = Application.Storage.getValue("answer") as String?;
        if (_pendingId != null) {
            _message = "답변 확인 중...";
        } else if (answer != null) {
            _message = answer;
        }
    }

    function onShow() as Void {
        if (_pendingId != null) {
            startPolling();
        }
    }

    function onHide() as Void {
        _timer.stop();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        // 원형 화면에서 글자가 잘리지 않도록 가운데 70%만 쓴다.
        var area = new WatchUi.TextArea({
            :text => _message,
            :color => Graphics.COLOR_WHITE,
            :font => [Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY],
            :justification => Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER,
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => WatchUi.LAYOUT_VALIGN_CENTER,
            :width => dc.getWidth() * 7 / 10,
            :height => dc.getHeight() * 7 / 10
        });
        area.draw(dc);
    }

    function send(prompt as String) as Void {
        _timer.stop();
        setPending(null);
        show("보내는 중...");
        request("/watch/requests", {"text" => prompt}, Communications.HTTP_REQUEST_METHOD_POST, method(:onSent));
    }

    function onSent(code as Number, data as Dictionary or String or Null) as Void {
        if (code == 200 && data instanceof Dictionary) {
            setPending(data["id"] as String);
            show("Muse의 답변을\n기다리는 중...");
            startPolling();
        } else {
            show(errorText(code));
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
            show("아직 답변이 없어요.\n나중에 다시 열어\n확인하세요");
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
                var answer = data["answer"] as String;
                Application.Storage.setValue("answer", answer);
                finish(answer);
            }
        } else if (code == 404) {
            finish("요청이 만료됐어요");
        } else if (code == 401) {
            _timer.stop();
            show(errorText(code));
        }
        // 그 밖의 오류는 일시적인 연결 문제로 보고 다음 확인 때 다시 시도한다.
    }

    private function startPolling() as Void {
        _timer.stop();
        _polls = 0;
        _timer.start(method(:poll), POLL_MS, true);
        poll();
    }

    private function finish(message as String) as Void {
        _timer.stop();
        setPending(null);
        show(message);
    }

    private function setPending(id as String?) as Void {
        _pendingId = id;
        if (id == null) {
            Application.Storage.deleteValue("pendingId");
        } else {
            Application.Storage.setValue("pendingId", id);
        }
    }

    private function show(message as String) as Void {
        _message = message;
        WatchUi.requestUpdate();
    }

    private function errorText(code as Number) as String {
        if (code == 401) {
            return "토큰을 확인하세요";
        }
        if (code == Communications.BLE_CONNECTION_UNAVAILABLE) {
            return "폰 연결을\n확인하세요";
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
