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

  /// Curated category list for the skill picker, matching exchangeable
  /// disciplines from DBMS Project (excluding non-exchangeable physical trades).
  static const skillCategories = [
    'Academics & Tutoring',
    'AI & Machine Learning',
    'API & Microservices',
    'Audio & Music Production',
    'Backend Development',
    'Big Data & Analytics',
    'Blockchain & Web3',
    'Business & Entrepreneurship',
    'Cloud Computing & DevOps',
    'Content & Copywriting',
    'Cybersecurity & IT',
    'Data Science & Analytics',
    'Database & DBMS',
    'Digital Marketing & SEO',
    'Finance & Accounting',
    'Frontend Development',
    'Full Stack Development',
    'Game Development',
    'Graphic Design & Creative',
    'Languages & Linguistics',
    'Mobile App Development',
    'Network & Systems Engineering',
    'Product & Project Management',
    'Programming & Software Engineering',
    'Quality Assurance & Testing',
    'Software Architecture',
    'Technical Writing & Documentation',
    'UI/UX & Product Design',
    'Video Editing & Animation',
    'Web Development',
    'Other',
  ];
}
