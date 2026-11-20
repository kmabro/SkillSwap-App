import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/config/app_config_values.dart';
import '../../core/errors/failures.dart';
import '../../domain/logic/attachment_util.dart';

/// Cloudinary configuration supplied at build time via --dart-define:
///   --dart-define=CLOUDINARY_CLOUD_NAME=your-cloud-name
///   --dart-define=CLOUDINARY_UPLOAD_PRESET=your-unsigned-preset
///
/// Only PUBLIC values are used (cloud name + unsigned upload preset name).
/// The API secret never enters the app; unsigned presets enforce format,
/// size and folder restrictions on Cloudinary's side.
class CloudinaryConfig {
  const CloudinaryConfig({
    required this.cloudName,
    required this.uploadPreset,
  });

  factory CloudinaryConfig.fromEnvironment() => const CloudinaryConfig(
        cloudName: String.fromEnvironment('CLOUDINARY_CLOUD_NAME',
            defaultValue: AppConfigValues.cloudinaryCloudName),
        uploadPreset: String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET',
            defaultValue: AppConfigValues.cloudinaryUploadPreset),
      );

  final String cloudName;
  final String uploadPreset;

  bool get isConfigured => cloudName.isNotEmpty && uploadPreset.isNotEmpty;
}

class CloudinaryUploadResult {
  const CloudinaryUploadResult({
    required this.url,
    required this.publicId,
    required this.resourceType,
  });

  /// Public HTTPS URL to store in Firestore (photoUrl / attachmentUrl).
  final String url;

  /// Cloudinary public id — kept for future deletion/overwrite via a backend.
  final String publicId;

  /// image | video | audio | raw (mapped to AttachmentKind by callers).
  final String resourceType;
}

/// Minimal Cloudinary unsigned-upload client (multipart POST to the
/// /auto/upload endpoint). Injectable [http.Client] keeps it unit-testable.
class CloudinaryClient {
  CloudinaryClient(this.config, {http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final CloudinaryConfig config;
  final http.Client _httpClient;

  bool get isConfigured => config.isConfigured;

  String _notConfiguredMessage(String what) =>
      'Cloudinary is not configured — $what is unavailable. Add '
      'CLOUDINARY_CLOUD_NAME and CLOUDINARY_UPLOAD_PRESET at build time '
      '(see mobile/README.md).';

  /// Upload an avatar image (jpg/jpeg/png/webp/gif, ≤10 MB).
  Future<CloudinaryUploadResult> uploadAvatar({
    required Uint8List bytes,
    required String fileName,
    required String uid,
  }) async {
    if (!AttachmentUtil.isAllowedAvatarBytes(bytes, fileName)) {
      throw const ValidationFailure(
          'Profile picture must be an image (JPG, PNG, WebP or GIF).');
    }
    if (!AttachmentUtil.isAvatarSizeAllowed(bytes.length)) {
      throw const ValidationFailure('Profile picture must be at most 10 MB.');
    }
    final safeExt = AttachmentUtil.detectImageExtension(bytes, fileName);
    final safeFileName = fileName.contains('.') ? fileName : 'avatar.$safeExt';
    return _upload(
      bytes: bytes,
      fileName: safeFileName,
      folder: 'skillswap/avatars/$uid',
      what: 'profile pictures',
    );
  }

  /// Upload a chat/report attachment (13 allowed extensions, ≤10 MB).
  Future<CloudinaryUploadResult> uploadAttachment({
    required Uint8List bytes,
    required String fileName,
    required String uid,
  }) async {
    if (!AttachmentUtil.isAllowedChatAttachment(fileName)) {
      throw const ValidationFailure(
          'Attachments must be one of: pdf, doc, docx, txt, jpg, jpeg, png, '
          'gif, mp3, wav, mp4, zip, rar.');
    }
    if (!AttachmentUtil.isAttachmentSizeAllowed(bytes.length)) {
      throw const ValidationFailure('Attachments must be at most 10 MB.');
    }
    return _upload(
      bytes: bytes,
      fileName: fileName,
      folder: 'skillswap/attachments/$uid',
      what: 'attachments',
    );
  }

  Future<CloudinaryUploadResult> _upload({
    required Uint8List bytes,
    required String fileName,
    required String folder,
    required String what,
  }) async {
    if (!isConfigured) {
      throw UnavailableFailure(_notConfiguredMessage(what));
    }

    final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/${config.cloudName}/auto/upload');
    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = config.uploadPreset
      ..fields['folder'] = folder
      ..files.add(http.MultipartFile.fromBytes('file', bytes,
          filename: fileName));

    http.StreamedResponse streamed;
    try {
      streamed = await _httpClient.send(request).timeout(
            const Duration(seconds: 60),
          );
    } on SocketException {
      throw const NetworkFailure(
          'Upload failed — check your internet connection.');
    } catch (e) {
      if (e is Failure) rethrow;
      throw NetworkFailure('Upload failed: $e');
    }

    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      var message = 'Upload rejected (HTTP ${streamed.statusCode}).';
      try {
        final decoded =
            body.isEmpty || !body.startsWith('{') ? <String, dynamic>{} : jsonDecode(body) as Map<String, dynamic>;
        final error = decoded['error'];
        if (error is Map && error['message'] is String) {
          message = error['message'] as String;
        }
      } catch (_) {}
      // Translate the two most common Cloudinary setup mistakes into
      // actionable guidance instead of raw API text.
      if (message.contains('must be whitelisted for unsigned uploads')) {
        throw const ValidationFailure(
            'Cloudinary preset is Signed, not Unsigned. Open Cloudinary → '
            'Settings → Upload → Upload presets → skillswap_uploads → set '
            'Signing Mode to Unsigned.');
      }
      if (message.contains('Unknown upload preset') ||
          message.contains('not found')) {
        throw const ValidationFailure(
            'Cloudinary preset "skillswap_uploads" does not exist. Create '
            'it in Cloudinary → Settings → Upload → Add upload preset '
            '(Signing Mode: Unsigned).');
      }
      throw ValidationFailure(message);
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final url = data['secure_url'] as String?;
    final publicId = data['public_id'] as String?;
    if (url == null || url.isEmpty) {
      throw const NetworkFailure('Cloudinary returned no image URL.');
    }
    return CloudinaryUploadResult(
      url: url,
      publicId: publicId ?? '',
      resourceType: (data['resource_type'] as String?) ?? 'raw',
    );
  }
}
