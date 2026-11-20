import 'dart:typed_data';

import '../../core/constants/app_constants.dart';

/// Attachment classification mirrored from the web app (file_type_for).
enum AttachmentKind { image, video, audio, file }

class AttachmentUtil {
  const AttachmentUtil._();

  static AttachmentKind kindForExtension(String extension) {
    switch (extension.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return AttachmentKind.image;
      case 'mp4':
        return AttachmentKind.video;
      case 'mp3':
      case 'wav':
        return AttachmentKind.audio;
      default:
        return AttachmentKind.file;
    }
  }

  static String? extensionOf(String fileNameOrUrl) {
    final withoutQuery = fileNameOrUrl.split('?').first;
    final dot = withoutQuery.lastIndexOf('.');
    if (dot < 0 || dot == withoutQuery.length - 1) return null;
    return withoutQuery.substring(dot + 1).toLowerCase();
  }

  static bool isAllowedChatAttachment(String fileNameOrUrl) {
    final ext = extensionOf(fileNameOrUrl);
    return ext != null && AppConstants.attachmentExtensions.contains(ext);
  }

  static bool isAllowedAvatar(String fileNameOrUrl) {
    final ext = extensionOf(fileNameOrUrl);
    return ext != null && AppConstants.avatarExtensions.contains(ext.toLowerCase());
  }

  /// Checks whether bytes match known image magic bytes or extension.
  static bool isAllowedAvatarBytes(Uint8List bytes, [String? fileName]) {
    if (fileName != null && fileName.isNotEmpty) {
      final ext = extensionOf(fileName);
      if (ext != null && AppConstants.avatarExtensions.contains(ext.toLowerCase())) {
        return true;
      }
    }
    if (bytes.length >= 4) {
      if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
        return true; // PNG
      }
      if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
        return true; // JPEG
      }
      if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38) {
        return true; // GIF
      }
      if (bytes.length >= 12 &&
          bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 &&
          bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
        return true; // WebP
      }
    }
    return false;
  }

  /// Returns 'png', 'jpg', 'webp' or 'gif' based on magic bytes or filename.
  static String detectImageExtension(Uint8List bytes, [String? fallbackFileName]) {
    if (fallbackFileName != null && fallbackFileName.isNotEmpty) {
      final ext = extensionOf(fallbackFileName);
      if (ext != null && ext.isNotEmpty) return ext.toLowerCase();
    }
    if (bytes.length >= 4) {
      if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
        return 'png';
      }
      if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
        return 'jpg';
      }
      if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38) {
        return 'gif';
      }
      if (bytes.length >= 12 &&
          bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 &&
          bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
        return 'webp';
      }
    }
    return 'jpg';
  }

  static bool isAvatarSizeAllowed(int bytes) =>
      bytes > 0 && bytes <= AppConstants.avatarMaxBytes;

  static bool isAttachmentSizeAllowed(int bytes) =>
      bytes > 0 && bytes <= AppConstants.attachmentMaxBytes;
}
