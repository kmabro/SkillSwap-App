import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/services/offline/offline_queue.dart';

void main() {
  group('PendingAction serialization', () {
    test('round-trips through JSON (what SharedPreferences stores)', () {
      final action = PendingAction(
        id: 'a1',
        kind: 'exchange_request',
        payload: const {
          'uid': 'me',
          'receiverUid': 'them',
          'teachSkillId': 's1',
          'teachSkillName': 'DART',
          'receiveSkillId': 's2',
          'receiveSkillName': 'GUITAR',
        },
        createdAt: DateTime(2026, 10, 29, 10, 30),
      );

      final restored = PendingAction.fromJson(action.toJson());

      expect(restored, isNotNull);
      expect(restored!.id, action.id);
      expect(restored.kind, action.kind);
      expect(restored.payload['receiveSkillName'], 'GUITAR');
      expect(restored.createdAt, action.createdAt);
      expect(restored.attempts, 0);
    });

    test('withAttempt increments without touching the payload', () {
      final action = PendingAction(
        id: 'a2',
        kind: 'chat_message',
        payload: const {'uid': 'me', 'otherUid': 'them', 'text': 'hi'},
        createdAt: DateTime(2026, 10, 29),
      );

      final retried = action.withAttempt().withAttempt();

      expect(retried.attempts, 2);
      expect(retried.id, action.id);
      expect(retried.payload['text'], 'hi');
    });

    test('malformed entries are rejected instead of throwing', () {
      expect(PendingAction.fromJson(const {'id': 'x'}), isNull);
      expect(
          PendingAction.fromJson(const {
            'id': 'x',
            'kind': 'chat_message',
            'payload': 'not-a-map',
          }),
          isNull);
    });
  });

  group('isOfflineError', () {
    test('recognises Firestore connectivity failures', () {
      expect(isOfflineError(Exception('UNAVAILABLE: backend unavailable')), isTrue);
      expect(isOfflineError(Exception('network-request-failed')), isTrue);
      expect(isOfflineError(Exception('Deadline exceeded')), isTrue);
      expect(isOfflineError(Exception('SocketException: failed host lookup')),
          isTrue);
    });

    test('does not treat business errors as connectivity problems', () {
      expect(isOfflineError(Exception('permission-denied')), isFalse);
      expect(isOfflineError(Exception('That username is already taken.')),
          isFalse);
    });
  });
}
