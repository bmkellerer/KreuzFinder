class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    required this.createdAt,
    this.privacyNoticeVersion,
    this.privacyNoticeAcceptedAt,
    this.email,
    this.supabaseUserId,
  });

  final int id;
  final String username;
  final String fullName;
  final String role;
  final DateTime createdAt;
  final String? privacyNoticeVersion;
  final DateTime? privacyNoticeAcceptedAt;
  final String? email;
  final String? supabaseUserId;

  bool get isAdmin => role == 'admin';
}
