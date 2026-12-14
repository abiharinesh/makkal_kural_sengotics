import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<void> printHtmlDocument(String html) async {
  final encoded = base64Encode(utf8.encode(html));
  final blobUrl = 'data:text/html;charset=utf-8;base64,$encoded';
  final popup = web.window.open('', '_blank');
  if (popup != null) {
    final doc = popup.document;
    doc.open();
    doc.write(html.toJS);
    doc.close();
    Future.delayed(const Duration(milliseconds: 250), () {
      popup.focus();
      popup.print();
    });
    return;
  }
  // Fallback if popup is blocked: download printable HTML
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = blobUrl;
  anchor.download = 'makkal-kural-a4-qr-sheet.html';
  anchor.click();
  Uint8List.fromList(const []);
}
