/// Stub for platform-specific download implementations.
Future<String> saveDownloadedBytes({
  required List<int> bytes,
  required String fileName,
}) async {
  throw UnsupportedError('Platform not supported for saving downloads');
}

Future<void> triggerDirectWebDownload({
  required String url,
  required String fileName,
}) async {
  throw UnsupportedError('Platform not supported for web download');
}
