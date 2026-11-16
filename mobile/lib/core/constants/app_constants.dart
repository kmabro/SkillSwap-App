/// Business constants mirrored from the SkillSwap web application
/// (app.py) so both clients enforce identical limits.
class AppConstants {
  AppConstants._();

  // Accounts
  static const usernameMinLength = 3;
  static const usernameMaxLength = 30;
  static const passwordMinLength = 8;
  static const nameMaxLength = 120;

  // Profile
  static const bioMaxLength = 300;
  static const locationMaxLength = 120;
  static const avatarMaxBytes = 2 * 1024 * 1024; // 2 MB
  static const avatarExtensions = {'jpg', 'jpeg', 'png'};

  // Skills
  static const skillNameMinLength = 2;
  static const skillNameMaxLength = 80;
  static const maxSkillsPerList = 10;

  // Messaging
  static const messageMaxLength = 2000;
  static const attachmentMaxBytes = 10 * 1024 * 1024; // 10 MB
  static const attachmentExtensions = {
    'pdf', 'doc', 'docx', 'txt', 'jpg', 'jpeg', 'png', 'gif',
    'mp3', 'wav', 'mp4', 'zip', 'rar',
  };

  // Reports
  static const reportDescriptionMaxLength = 1000;

  // Assistant
  static const chatMessageMaxLength = 500;
  static const chatRateMaxRequests = 12;
  static const chatRateWindowSeconds = 60;

  // Presence / sessions
  static const presenceActiveSeconds = 90;
  static const sessionHeartbeatWindowSeconds = 30;

  /// Exchanges with no activity for this long are auto-terminated
  /// (mirrors AUTO_EXPIRE_INACTIVE_SESSIONS, 30 days).
  static const autoTerminateInactiveDays = 30;

  // Platform settings keys (Firestore platformSettings/{key}.enabled)
  static const settingAllowNewRegistrations = 'ALLOW_NEW_REGISTRATIONS';
  static const settingAllowUserReports = 'ALLOW_USER_REPORTS';
  static const settingAllowSessionCreation = 'ALLOW_SESSION_CREATION';
  static const settingAutoExpireInactiveSessions = 'AUTO_EXPIRE_INACTIVE_SESSIONS';
  static const settingAllowRatingAfterSession = 'ALLOW_RATING_AFTER_SESSION';
  static const settingRequireFeedbackSubmission = 'REQUIRE_FEEDBACK_SUBMISSION';

  /// Curated category list for the skill picker. The web app ships a ~290-item
  /// picklist plus "Other"; the mobile picker uses this condensed set (the
  /// category is stored as a plain string either way, and free-text custom
  /// categories remain supported).
  static const skillCategories = [
    'Academics & Tutoring',
    'Acting & Drama',
    'Animation',
    'Art & Drawing',
    'Astronomy',
    'Baking',
    'Biology',
    'Business & Entrepreneurship',
    'Career Guidance',
    'Chemistry',
    'Coding & Programming',
    'Communication Skills',
    'Cooking',
    'Crafts & DIY',
    'Crypto & Fintech',
    'Dance',
    'Data Science',
    'Design Thinking',
    'Economics',
    'Electronics',
    'Engineering',
    'Environment & Sustainability',
    'Fashion Design',
    'Film & Video Editing',
    'Finance & Investing',
    'Fitness & Exercise',
    'Gardening',
    'Graphic Design',
    'Health & Nutrition',
    'History',
    'Home Improvement',
    'Languages',
    'Leadership & Management',
    'Marketing',
    'Mathematics',
    'Meditation & Mindfulness',
    'Mobile App Development',
    'Music & Instruments',
    'Photography',
    'Physics',
    'Podcasting',
    'Public Speaking',
    'Robotics',
    'Science',
    'SEO & Content Writing',
    'Social Media',
    'Soft Skills',
    'Sports & Athletics',
    'Statistics',
    'Teaching & Pedagogy',
    'Technology & IT',
    'UI/UX Design',
    'Video Game Development',
    'Web Development',
    'Writing & Blogging',
    'Yoga & Wellness',
    'Other',
  ];
}
