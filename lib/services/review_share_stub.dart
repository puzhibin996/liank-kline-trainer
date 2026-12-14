import 'dart:typed_data';

/// 非 Web / 非 IO 平台（理论上不会走到）的兜底实现
const String exportHint = '当前平台暂不支持导出图片';

Future<String?> saveReviewImage(String fileName, Uint8List bytes) async => null;
