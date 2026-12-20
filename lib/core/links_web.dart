import 'dart:js_interop';

@JS('open')
external JSAny? _windowOpen(JSString url, JSString target);

/// Web 平台：在新标签页打开公开链接。
Future<bool> openLinkImpl(String url) async {
  try {
    _windowOpen(url.toJS, '_blank'.toJS);
    return true;
  } catch (_) {
    return false;
  }
}
