import 'dart:js_interop';
import 'dart:typed_data';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

/// Saves downloaded bytes directly to the browser's download manager using a Blob object URL
/// so that the file is saved directly in the app without opening or navigating to a new web tab.
Future<String> saveDownloadedBytes({
  required List<int> bytes,
  required String fileName,
}) async {
  final u8List = Uint8List.fromList(bytes);
  final blob = web.Blob([u8List.toJS].toJS);
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';

  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();

  web.URL.revokeObjectURL(url);
  return 'Downloaded $fileName';
}

/// Fallback if direct bytes fetch is blocked: triggers download via HTML anchor.
Future<void> triggerDirectWebDownload({
  required String url,
  required String fileName,
}) async {
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';

  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
}
