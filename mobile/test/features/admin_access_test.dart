import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/core/config/admin_access.dart';
import 'package:skillswap_mobile/features/admin/widgets/admin_gate.dart';

void main() {
  tearDown(() {
    AdminSession.now = DateTime.now;
    AdminSession.lock();
  });

  group('AdminAccess (routing hint only)', () {
    test('normalizes case and whitespace', () {
      expect(
        AdminAccess.normalize('  Admin@Example.COM  '),
        'admin@example.com',
      );
    });

    test('matches only the configured email', () {
      const configured = 'kmabro786110@gmail.com';
      expect(
        AdminAccess.matches(' KMABRO786110@GMAIL.COM ', configured),
        isTrue,
      );
      expect(AdminAccess.matches('someone@example.com', configured), isFalse);
      expect(AdminAccess.matches(configured, ''), isFalse);
      expect(AdminAccess.matches(null, configured), isFalse);
    });
  });

  group('AdminSession', () {
    test('stays locked until the matching uid unlocks it', () {
      expect(AdminSession.isUnlocked('u1'), isFalse);
      AdminSession.unlock('u1');
      expect(AdminSession.isUnlocked('u1'), isTrue);
      expect(AdminSession.isUnlocked('u2'), isFalse);
      expect(AdminSession.isUnlocked(null), isFalse);
    });

    test('expires automatically after 30 minutes', () {
      var now = DateTime(2026, 1, 1, 12);
      AdminSession.now = () => now;
      AdminSession.unlock('u1');

      now = now.add(const Duration(minutes: 29));
      expect(AdminSession.isUnlocked('u1'), isTrue);
      expect(AdminSession.remaining, const Duration(minutes: 1));

      now = now.add(const Duration(minutes: 2));
      expect(AdminSession.isUnlocked('u1'), isFalse);
      expect(AdminSession.remaining, Duration.zero);
    });

    test('lock notifies listeners so the gate relocks immediately', () {
      AdminSession.unlock('u1');
      final before = AdminSession.revision.value;
      AdminSession.lock();
      expect(AdminSession.revision.value, before + 1);
      expect(AdminSession.isUnlocked('u1'), isFalse);
    });
  });
}
