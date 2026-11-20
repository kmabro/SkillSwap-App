import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'file_downloader_stub.dart'
    if (dart.library.js_interop) 'file_downloader_web.dart'
    if (dart.library.io) 'file_downloader_io.dart';

class FileDownloader {
  /// Downloads a file or image directly in-app to the device storage
  /// without redirecting or navigating out to an external web browser.
  static Future<String> downloadFile({
    required String url,
    required String fileName,
  }) async {
    try {
      final uri = Uri.parse(url);
      final response = await http.get(uri);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return await saveDownloadedBytes(
          bytes: response.bodyBytes,
          fileName: fileName,
        );
      }
    } catch (_) {
      if (kIsWeb) {
        await triggerDirectWebDownload(url: url, fileName: fileName);
        return 'Downloaded $fileName';
      }
      rethrow;
    }

    if (kIsWeb) {
      await triggerDirectWebDownload(url: url, fileName: fileName);
      return 'Downloaded $fileName';
    }

    throw Exception('Failed to download file from server');
  }
}
