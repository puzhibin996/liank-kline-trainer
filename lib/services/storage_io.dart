import 'dart:io';

String? _dbPath;

String _path() {
  if (_dbPath != null) return _dbPath!;
  final base = Platform.environment['APPDATA'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;
  final sep = Platform.pathSeparator;
  final dir = Directory('$base$sep.ktrain');
  try {
    if (!dir.existsSync()) dir.createSync(recursive: true);
  } catch (_) {}
  _dbPath = [dir.path, 'db.json'].join(sep);
  return _dbPath!;
}

String? readDb() {
  try {
    final file = File(_path());
    if (file.existsSync()) return file.readAsStringSync();
  } catch (_) {}
  return null;
}

Future<void> writeDb(String data) async {
  try {
    await File(_path()).writeAsString(data, flush: true);
  } catch (_) {}
}
