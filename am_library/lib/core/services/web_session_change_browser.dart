import 'dart:html' as html;
import 'dart:math';

const _sessionRevisionKey = 'asrax.web-session-revision';

void notifyWebSessionChange() {
  try {
    final revision =
        '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';
    html.window.localStorage[_sessionRevisionKey] = revision;
  } catch (_) {
    // Browsers can disable local storage. Server-side session checks still apply.
  }
}

void reloadOnWebSessionChange() {
  html.window.onStorage.listen((event) {
    if (event.key == _sessionRevisionKey && event.newValue != null) {
      html.window.location.reload();
    }
  });
}
