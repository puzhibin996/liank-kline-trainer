import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'links_stub.dart' if (dart.library.js_interop) 'links_web.dart' as impl;

/// 统一的外链打开方式：Web 新标签页；其他平台复制链接并提示。
/// 打开失败时给出明确反馈，避免点击无响应。
Future<void> openExternalLink(BuildContext context, String rawUrl) async {
  final url = rawUrl.trim();
  if (url.isEmpty) return;
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
    _toast(context, '该链接不是有效的公开地址');
    return;
  }
  final opened = await impl.openLinkImpl(url);
  if (opened) return;
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) _toast(context, '链接已复制，可在浏览器中打开');
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
      duration: const Duration(seconds: 3),
    ),
  );
}
