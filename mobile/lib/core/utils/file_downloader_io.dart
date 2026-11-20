import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Saves downloaded bytes directly to local storage (Downloads/Documents directory).
Future<String> saveDownloadedBytes({
  required List<int> bytes,
  required String fileName,
}) async {
  Directory? targetDir;
  if (Platform.isAndroid) {
    try {
      targetDir = await getDownloadsDirectory();
    } catch (_) {}
    targetDir ??= await getExternalStorageDirectory();
  } else if (Platform.isIOS || Platform.isMacOS) {
    targetDir = await getApplicationDocumentsDirectory();
  } else {
    try {
      targetDir = await getDownloadsDirectory();
    } catch (_) {}
  }
  targetDir ??= await getApplicationDocumentsDirectory();

  final safeName = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final filePath = '${targetDir.path}/$safeName';
  final file = File(filePath);
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<void> triggerDirectWebDownload({
  required String url,
  required String fileName,
}) async {
  // No-op on mobile / desktop platforms.
}
