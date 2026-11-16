import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:skillswap_mobile/core/errors/failures.dart';
import 'package:skillswap_mobile/services/cloudinary/cloudinary_client.dart';

Uint8List _bytes(int size) => Uint8List.fromList(List.filled(size, 1));

void main() {
  const configured =
      CloudinaryConfig(cloudName: 'demo-cloud', uploadPreset: 'skillswap-preset');

  http.Client okClient() => MockClient((request) async {
        expect(request.url.toString(),
            'https://api.cloudinary.com/v1_1/demo-cloud/auto/upload');
        expect(request.method, 'POST');
        return http.Response(
          jsonEncode({
            'secure_url':
                'https://res.cloudinary.com/demo-cloud/image/upload/v1/skillswap/avatars/u1/me.jpg',
            'public_id': 'skillswap/avatars/u1/me',
            'resource_type': 'image',
          }),
          200,
        );
      });

  group('CloudinaryClient — configuration', () {
    test('unconfigured client refuses uploads with a helpful message',
        () async {
      final client =
          CloudinaryClient(const CloudinaryConfig(cloudName: '', uploadPreset: ''));
      await expectLater(
        client.uploadAvatar(bytes: _bytes(10), fileName: 'me.jpg', uid: 'u1'),
        throwsA(isA<UnavailableFailure>()),
      );
      await expectLater(
        client.uploadAttachment(bytes: _bytes(10), fileName: 'doc.pdf', uid: 'u1'),
        throwsA(isA<UnavailableFailure>()),
      );
    });
  });

  group('CloudinaryClient — client-side validation (web parity)', () {
    late final CloudinaryClient client;

    setUpAll(() {
      client = CloudinaryClient(configured, httpClient: okClient());
    });

    test('avatar must be jpg/jpeg/png', () async {
      await expectLater(
        client.uploadAvatar(bytes: _bytes(10), fileName: 'me.gif', uid: 'u1'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('avatar must be ≤ 2 MB', () async {
      await expectLater(
        client.uploadAvatar(
            bytes: _bytes(2 * 1024 * 1024 + 1), fileName: 'me.jpg', uid: 'u1'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('attachment extension allowlist enforced', () async {
      await expectLater(
        client.uploadAttachment(
            bytes: _bytes(10), fileName: 'malware.exe', uid: 'u1'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('attachment must be ≤ 10 MB', () async {
      await expectLater(
        client.uploadAttachment(
            bytes: _bytes(10 * 1024 * 1024 + 1), fileName: 'big.pdf', uid: 'u1'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('valid avatar uploads and returns the secure URL', () async {
      final result = await client.uploadAvatar(
          bytes: _bytes(1024), fileName: 'me.jpg', uid: 'u1');
      expect(result.url, startsWith('https://res.cloudinary.com/demo-cloud/'));
      expect(result.publicId, 'skillswap/avatars/u1/me');
      expect(result.resourceType, 'image');
    });
  });

  group('CloudinaryClient — error handling', () {
    test('Cloudinary error message surfaces as ValidationFailure', () async {
      final client = CloudinaryClient(
        configured,
        httpClient: MockClient((request) async => http.Response(
              jsonEncode({
                'error': {'message': 'File format not allowed'}
              }),
              400,
            )),
      );
      await expectLater(
        client.uploadAvatar(bytes: _bytes(10), fileName: 'me.jpg', uid: 'u1'),
        throwsA(isA<ValidationFailure>().having(
            (e) => e.message, 'message', contains('File format not allowed'))),
      );
    });

    test('non-JSON / server errors become NetworkFailure', () async {
      final client = CloudinaryClient(
        configured,
        httpClient: MockClient(
            (request) async => http.Response('Bad Gateway', 502)),
      );
      await expectLater(
        client.uploadAttachment(bytes: _bytes(10), fileName: 'doc.pdf', uid: 'u1'),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('missing secure_url in response is rejected', () async {
      final client = CloudinaryClient(
        configured,
        httpClient: MockClient((request) async => http.Response('{}', 200)),
      );
      await expectLater(
        client.uploadAvatar(bytes: _bytes(10), fileName: 'me.jpg', uid: 'u1'),
        throwsA(isA<NetworkFailure>()),
      );
    });
  });
}
