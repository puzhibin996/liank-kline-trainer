// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

const _key = 'ktrain_local_db_v1';

String? readDb() {
  try {
    return html.window.localStorage[_key];
  } catch (_) {
    return null;
  }
}

Future<void> writeDb(String data) async {
  try {
    html.window.localStorage[_key] = data;
  } catch (_) {}
}
