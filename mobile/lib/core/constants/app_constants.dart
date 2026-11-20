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
  static const avatarMaxBytes = 10 * 1024 * 1024; // 10 MB
  static const avatarExtensions = {
    'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic', 'avif',
  };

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

  /// Curated category list for the skill picker, matching individual exchangeable
  /// disciplines from DBMS Project (without '&' combinations).
  static const skillCategories = [
    'Academic Tutoring',
    'Accounting and Finance',
    'API Development',
    'Artificial Intelligence',
    'Audio and Music Production',
    'Backend Development',
    'Big Data Technologies',
    'Blockchain Development',
    'Business Development',
    'Cloud Computing',
    'Communication Skills',
    'Computer Vision',
    'Content Writing',
    'Copywriting',
    'Cybersecurity',
    'Data Analysis',
    'Data Engineering',
    'Data Science',
    'Database Administration',
    'Deep Learning',
    'Desktop Application Development',
    'DevOps Engineering',
    'Digital Marketing',
    'Embedded Systems Development',
    'Entrepreneurship',
    'Frontend Development',
    'Full Stack Development',
    'Game Development',
    'Graphic Design',
    'Information Security',
    'IT Support',
    'Languages and Linguistics',
    'Machine Learning',
    'Microservices Architecture',
    'Mobile App Development',
    'Motion Graphics',
    'Natural Language Processing',
    'Network Engineering',
    'Platform Engineering',
    'Product Design',
    'Product Management',
    'Programming',
    'Project Management',
    'Public Speaking',
    'Quality Assurance',
    'Search Engine Optimization',
    'Site Reliability Engineering',
    'Smart Contract Development',
    'Social Media Marketing',
    'Software Architecture',
    'Software Engineering',
    'System Administration',
    'Technical Support',
    'Technical Writing',
    'Testing and Debugging',
    'UI Design',
    'UX Design',
    'Video Editing',
    'Web Development',
    'Web3 Development',
    'Other',
  ];
}
