class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.crossId,
    required this.action,
    required this.createdAt,
    required this.userId,
    required this.userName,
    this.oldValue,
    this.newValue,
  });

  final int id;
  final int crossId;
  final String action;
  final String? oldValue;
  final String? newValue;
  final int userId;
  final String userName;
  final DateTime createdAt;
}
