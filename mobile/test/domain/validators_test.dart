import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/logic/validators.dart';

void main() {
  group('username', () {
    test('accepts valid lowercase usernames', () {
      expect(Validators.username('alice_01'), isNull);
      expect(Validators.username('ab.cd'), isNull);
      expect(Validators.username('a' * 30), isNull);
    });

    test('normalizes trim, case and spaces', () {
      expect(Validators.normalizeUsername('  Alice Cooper '), 'alice cooper');
    });

    test('rejects invalid usernames', () {
      expect(Validators.username('ab'), isNotNull); // too short
      expect(Validators.username('a' * 31), isNotNull); // too long
      expect(Validators.username('has space'), isNotNull); // spaces
      // Uppercase is normalized to lowercase (web parity), not rejected.
      expect(Validators.username('UPPER'), isNull);
      expect(Validators.username('dollar\$'), isNotNull); // bad char
      expect(Validators.username(''), isNotNull);
      expect(Validators.username(null), isNotNull);
    });
  });

  group('email', () {
    test('accepts valid emails (lowercased)', () {
      expect(Validators.email('User@Example.COM'), isNull);
      expect(Validators.email('a.b+c@sub.domain.org'), isNull);
    });

    test('rejects invalid emails', () {
      expect(Validators.email('nope'), isNotNull);
      expect(Validators.email('a@b'), isNotNull);
      expect(Validators.email('a b@c.d'), isNotNull);
      expect(Validators.email(''), isNotNull);
      expect(Validators.email(null), isNotNull);
    });
  });

  group('password', () {
    test('requires at least 8 characters', () {
      expect(Validators.password('1234567'), isNotNull);
      expect(Validators.password('12345678'), isNull);
      expect(Validators.password(null), isNotNull);
    });
  });

  group('name', () {
    test('required and bounded', () {
      expect(Validators.name(''), isNotNull);
      expect(Validators.name('   '), isNotNull);
      expect(Validators.name('Ada Lovelace'), isNull);
      expect(Validators.name('x' * 121), isNotNull);
    });
  });

  group('bio / location', () {
    test('bio max 300', () {
      expect(Validators.bio('x' * 300), isNull);
      expect(Validators.bio('x' * 301), isNotNull);
      expect(Validators.bio(null), isNull);
    });

    test('location max 120', () {
      expect(Validators.location('x' * 120), isNull);
      expect(Validators.location('x' * 121), isNotNull);
    });
  });

  group('skillName', () {
    test('normalizes to uppercase with collapsed whitespace', () {
      expect(Validators.normalizeSkillName('  python   scripting '), 'PYTHON SCRIPTING');
    });

    test('formatSkillDisplayName converts mixed/upper/lower cases properly', () {
      expect(Validators.formatSkillDisplayName('PyThon'), 'Python');
      expect(Validators.formatSkillDisplayName('python'), 'Python');
      expect(Validators.formatSkillDisplayName('PYTHON'), 'Python');
      expect(Validators.formatSkillDisplayName('c++'), 'C++');
      expect(Validators.formatSkillDisplayName('C++'), 'C++');
      expect(Validators.formatSkillDisplayName('c#'), 'C#');
      expect(Validators.formatSkillDisplayName('JAVA'), 'Java');
      expect(Validators.formatSkillDisplayName('web dev'), 'Web Dev');
      expect(Validators.formatSkillDisplayName('mobile app development'),
          'Mobile App Development');
      expect(Validators.formatSkillDisplayName('ui/ux'), 'UI/UX');
      expect(Validators.formatSkillDisplayName('UI/UX'), 'UI/UX');
      expect(Validators.formatSkillDisplayName('react.js'), 'React.js');
      expect(Validators.formatSkillDisplayName('node.js'), 'Node.js');
      expect(Validators.formatSkillDisplayName('flutter'), 'Flutter');
    });

    test('accepts valid skill names', () {
      expect(Validators.skillName('Python'), isNull);
      expect(Validators.skillName('C++'), isNull);
      expect(Validators.skillName('Node.JS'), isNull);
      expect(Validators.skillName('Public Speaking (Advanced)'), isNull);
      expect(Validators.skillName('A/B Testing'), isNull);
    });

    test('rejects bad names', () {
      expect(Validators.skillName('A'), isNotNull); // too short
      expect(Validators.skillName('X' * 81), isNotNull); // too long
      expect(Validators.skillName('Skill!'), isNotNull); // invalid char
      expect(Validators.skillName('Ünicode'), isNotNull); // non-ASCII
      expect(Validators.skillName(''), isNotNull);
    });
  });

  group('message', () {
    test('empty text requires attachment', () {
      expect(Validators.message('', attachmentProvided: false), isNotNull);
      expect(Validators.message('', attachmentProvided: true), isNull);
      expect(Validators.message('hi', attachmentProvided: false), isNull);
    });

    test('max 2000 characters', () {
      expect(Validators.message('x' * 2000), isNull);
      expect(Validators.message('x' * 2001), isNotNull);
    });

    test('trims before checking emptiness', () {
      expect(Validators.message('   ', attachmentProvided: false), isNotNull);
    });
  });

  group('chatMessage (assistant)', () {
    test('empty rejected', () {
      expect(Validators.chatMessage(''), isNotNull);
      expect(Validators.chatMessage('   '), isNotNull);
    });

    test('over 500 chars rejected (web parity)', () {
      expect(Validators.chatMessage('x' * 500), isNull);
      expect(Validators.chatMessage('x' * 501), isNotNull);
    });
  });

  group('reportDescription / feedback / rating', () {
    test('report description max 1000', () {
      expect(Validators.reportDescription('x' * 1000), isNull);
      expect(Validators.reportDescription('x' * 1001), isNotNull);
    });

    test('feedback required flag', () {
      expect(Validators.feedback('', required: true), isNotNull);
      expect(Validators.feedback('', required: false), isNull);
      expect(Validators.feedback('great!', required: true), isNull);
    });

    test('rating must be int 1..5', () {
      expect(Validators.rating(1), 1);
      expect(Validators.rating(5), 5);
      expect(Validators.rating(0), isNull);
      expect(Validators.rating(6), isNull);
      expect(Validators.rating(null), isNull);
    });
  });
}
