class AppConstants {
  static const String appName = 'DarkStore';
  static const String teamName = 'DarkRoot Team';

  // Firebase paths
  static const String appsPath = 'apps';
  static const String reviewsPath = 'reviews';
  static const String submissionsPath = 'submissions';

  // Defaults
  static const int pageSize = 20;
  static const Duration searchDebounce = Duration(milliseconds: 350);
  static const Duration cacheDuration = Duration(hours: 6);
}
