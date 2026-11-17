import '../../core/constants/app_constants.dart';

/// Input validation rules ported from the web app (normalize_username,
/// validate_skill_name, profile edit, messaging, reports, ratings).
class Validators {
  const Validators._();

  static final RegExp _usernameRegExp = RegExp(r'^[a-z0-9_.]{3,30}$');
  static final RegExp _emailRegExp =
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _skillNameRegExp =
      RegExp(r'^[a-zA-Z0-9+#.\-&/() ]+$');

  /// Known tech acronyms and proper names for automatic casing.
  static final Map<String, String> _techCasingMap = {
    'c++': 'C++',
    'c#': 'C#',
    'c': 'C',
    'r': 'R',
    'go': 'Go',
    'golang': 'Go',
    'php': 'PHP',
    'sql': 'SQL',
    'nosql': 'NoSQL',
    'mysql': 'MySQL',
    'postgresql': 'PostgreSQL',
    'postgres': 'PostgreSQL',
    'mongodb': 'MongoDB',
    'html': 'HTML',
    'css': 'CSS',
    'html/css': 'HTML/CSS',
    'html5': 'HTML5',
    'css3': 'CSS3',
    'js': 'JavaScript',
    'javascript': 'JavaScript',
    'ts': 'TypeScript',
    'typescript': 'TypeScript',
    'node': 'Node.js',
    'node.js': 'Node.js',
    'nodejs': 'Node.js',
    'react': 'React',
    'react.js': 'React.js',
    'reactjs': 'React.js',
    'react native': 'React Native',
    'vue': 'Vue.js',
    'vue.js': 'Vue.js',
    'vuejs': 'Vue.js',
    'angular': 'Angular',
    'next.js': 'Next.js',
    'nextjs': 'Next.js',
    'nuxt': 'Nuxt.js',
    'svelte': 'Svelte',
    'flutter': 'Flutter',
    'dart': 'Dart',
    'python': 'Python',
    'java': 'Java',
    'kotlin': 'Kotlin',
    'swift': 'Swift',
    'swiftui': 'SwiftUI',
    'rust': 'Rust',
    'graphql': 'GraphQL',
    'rest api': 'REST API',
    'api': 'API',
    'apis': 'APIs',
    'docker': 'Docker',
    'kubernetes': 'Kubernetes',
    'k8s': 'Kubernetes',
    'devops': 'DevOps',
    'git': 'Git',
    'github': 'GitHub',
    'gitlab': 'GitLab',
    'figma': 'Figma',
    'ui/ux': 'UI/UX',
    'ui': 'UI',
    'ux': 'UX',
    'ai': 'AI',
    'ml': 'ML',
    'ai/ml': 'AI/ML',
    'nlp': 'NLP',
    'seo': 'SEO',
    'aws': 'AWS',
    'gcp': 'GCP',
    'azure': 'Azure',
    'linux': 'Linux',
    'ci/cd': 'CI/CD',
    'oop': 'OOP',
    'dbms': 'DBMS',
    'rdbms': 'RDBMS',
    'ios': 'iOS',
    'macos': 'macOS',
    'android': 'Android',
    '3d': '3D',
    '2d': '2D',
  };

  /// Trim → lowercase; must match ^[a-z0-9_.]{3,30}$ (no spaces).
  static String? username(String? input) {
    final normalized = normalizeUsername(input);
    if (!_usernameRegExp.hasMatch(normalized)) {
      return 'Username must be 3–30 characters: lowercase letters, digits, '
          'dots or underscores.';
    }
    return null;
  }

  static String normalizeUsername(String? input) =>
      (input ?? '').trim().toLowerCase();

  static String? email(String? input) {
    final value = (input ?? '').trim().toLowerCase();
    if (value.isEmpty || !_emailRegExp.hasMatch(value)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? password(String? input) {
    if ((input ?? '').length < AppConstants.passwordMinLength) {
      return 'Password must be at least ${AppConstants.passwordMinLength} characters.';
    }
    return null;
  }

  static String? name(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Enter your name.';
    if (value.length > AppConstants.nameMaxLength) {
      return 'Name is too long.';
    }
    return null;
  }

  static String? bio(String? input) {
    if ((input ?? '').length > AppConstants.bioMaxLength) {
      return 'Bio must be at most ${AppConstants.bioMaxLength} characters.';
    }
    return null;
  }

  static String? location(String? input) {
    if ((input ?? '').length > AppConstants.locationMaxLength) {
      return 'Location must be at most ${AppConstants.locationMaxLength} characters.';
    }
    return null;
  }

  /// Skill name: collapse whitespace → uppercase; 2–80 chars; restricted
  /// charset (web validate_skill_name).
  static String? skillName(String? input) {
    final normalized = normalizeSkillName(input);
    if (normalized.length < AppConstants.skillNameMinLength ||
        normalized.length > AppConstants.skillNameMaxLength) {
      return 'Skill name must be ${AppConstants.skillNameMinLength}–'
          '${AppConstants.skillNameMaxLength} characters.';
    }
    if (!_skillNameRegExp.hasMatch(normalized)) {
      return 'Skill name contains invalid characters.';
    }
    return null;
  }

  static String normalizeSkillName(String? input) =>
      (input ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Automatically formats skill names to proper display casing (e.g. PyThon -> Python,
  /// c++ -> C++, web dev -> Web Dev, UI/UX -> UI/UX).
  static String formatSkillDisplayName(String? input) {
    final clean = (input ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return '';

    final lower = clean.toLowerCase();
    if (_techCasingMap.containsKey(lower)) {
      return _techCasingMap[lower]!;
    }

    final words = clean.split(' ');
    final formattedWords = words.map((word) {
      if (word.isEmpty) return word;
      final wLower = word.toLowerCase();
      if (_techCasingMap.containsKey(wLower)) {
        return _techCasingMap[wLower]!;
      }

      if (word.contains('/')) {
        return word
            .split('/')
            .map((part) =>
                _techCasingMap[part.toLowerCase()] ?? _capitalizeWord(part))
            .join('/');
      }
      if (word.contains('&')) {
        return word
            .split('&')
            .map((part) =>
                _techCasingMap[part.trim().toLowerCase()] ??
                _capitalizeWord(part.trim()))
            .join(' & ');
      }

      const smallWords = {
        'and',
        'of',
        'in',
        'on',
        'at',
        'to',
        'for',
        'with',
        'by'
      };
      if (smallWords.contains(wLower) && word != words.first) {
        return wLower;
      }

      return _capitalizeWord(word);
    });

    return formattedWords.join(' ');
  }

  static String _capitalizeWord(String word) {
    if (word.isEmpty) return word;
    final lower = word.toLowerCase();
    if (_techCasingMap.containsKey(lower)) {
      return _techCasingMap[lower]!;
    }
    if (lower == 'ios') return 'iOS';
    if (lower == 'macos') return 'macOS';

    // Keep already well-formed short acronyms (e.g. CAD, AWS, SEO)
    if (word.length >= 2 &&
        word.length <= 4 &&
        word == word.toUpperCase() &&
        !word.contains(RegExp(r'[0-9]'))) {
      return word;
    }

    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }

  static String? message(String? input, {bool attachmentProvided = false}) {
    final value = (input ?? '').trim();
    if (value.isEmpty && !attachmentProvided) {
      return 'Type a message or attach a file.';
    }
    if (value.length > AppConstants.messageMaxLength) {
      return 'Messages are limited to ${AppConstants.messageMaxLength} characters.';
    }
    return null;
  }

  static String? chatMessage(String? input) {
    final value = (input ?? '').trim();
    if (value.isEmpty) return 'Please enter a message.';
    if (value.length > AppConstants.chatMessageMaxLength) {
      return 'Please keep your message under '
          '${AppConstants.chatMessageMaxLength} characters.';
    }
    return null;
  }

  static String? reportDescription(String? input) {
    final value = (input ?? '').trim();
    if (value.length > AppConstants.reportDescriptionMaxLength) {
      return 'Description must be at most '
          '${AppConstants.reportDescriptionMaxLength} characters.';
    }
    return null;
  }

  static String? feedback(String? input, {required bool required}) {
    final value = (input ?? '').trim();
    if (required && value.isEmpty) {
      return 'Please describe your experience.';
    }
    return null;
  }

  /// Integer 1..5 (web rating CheckConstraint).
  static int? rating(int? value) {
    if (value == null || value < 1 || value > 5) return null;
    return value;
  }
}
