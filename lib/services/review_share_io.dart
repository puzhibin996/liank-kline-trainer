import 'dart:io';
import 'dart:typed_data';

const String exportHint = '保存到本机 .ktrain/exports 目录';

Future<String?> saveReviewImage(String fileName, Uint8List bytes) async {
  try {
    final base =
        Platform.environment['APPDATA'] ??
        Platform.environment['HOME'] ??
        Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    final dir = Directory('$base$sep.ktrain${sep}exports');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final file = File([dir.path, fileName].join(sep));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}
