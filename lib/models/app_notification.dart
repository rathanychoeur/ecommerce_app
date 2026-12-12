import '../core/utils/json_parsers.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    this.relatedOrderId,
    required this.isRead,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String title;
  final String body;
  final String type;
  final String? relatedOrderId;
  final bool isRead;
  final DateTime? createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      title: (json['title'] ?? '') as String,
      body: (json['body'] ?? '') as String,
      type: (json['type'] ?? 'order') as String,
      relatedOrderId: json['related_order_id'] as String?,
      isRead: (json['is_read'] ?? false) as bool,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}
