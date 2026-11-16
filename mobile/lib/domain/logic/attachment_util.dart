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
    return ext != null && AppConstants.avatarExtensions.contains(ext);
  }

  static bool isAvatarSizeAllowed(int bytes) =>
      bytes > 0 && bytes <= AppConstants.avatarMaxBytes;

  static bool isAttachmentSizeAllowed(int bytes) =>
      bytes > 0 && bytes <= AppConstants.attachmentMaxBytes;
}
