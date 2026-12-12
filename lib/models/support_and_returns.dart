import '../core/utils/json_parsers.dart';

class ReturnRequestModel {
  const ReturnRequestModel({
    required this.id,
    required this.orderId,
    required this.userId,
    required this.reason,
    this.details = '',
    this.photoUrls = const [],
    this.refundDestination = 'wallet',
    required this.status,
    this.adminNote,
    this.orderNumber,
    this.orderTotal,
    this.customerName,
    this.customerEmail,
    this.reviewedAt,
    this.createdAt,
  });

  final String id;
  final String orderId;
  final String userId;
  final String reason;
  final String details;
  final List<String> photoUrls;
  final String refundDestination;
  final String status;
  final String? adminNote;
  final String? orderNumber;
  final double? orderTotal;
  final String? customerName;
  final String? customerEmail;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  factory ReturnRequestModel.fromJson(Map<String, dynamic> json) {
    final order = json['orders'] as Map?;
    final profile = json['profiles'] as Map?;
    return ReturnRequestModel(
      id: (json['id'] ?? '') as String,
      orderId: (json['order_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      reason: (json['reason'] ?? '') as String,
      details: (json['details'] ?? '') as String,
      photoUrls: parseStringList(json['photo_urls']),
      refundDestination: (json['refund_destination'] ?? 'wallet') as String,
      status: (json['status'] ?? 'pending') as String,
      adminNote: json['admin_note'] as String?,
      orderNumber: order?['order_number'] as String?,
      orderTotal: parseNullableDouble(order?['total_amount']),
      customerName: profile?['full_name'] as String?,
      customerEmail: profile?['email'] as String?,
      reviewedAt: parseDateTime(json['reviewed_at']),
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class SupportTicketModel {
  const SupportTicketModel({
    required this.id,
    required this.userId,
    this.orderId,
    required this.subject,
    this.category = 'order_help',
    required this.status,
    this.lastMessageAt,
    this.createdAt,
    this.orderNumber,
    this.customerName,
    this.customerEmail,
  });

  final String id;
  final String userId;
  final String? orderId;
  final String subject;
  final String category;
  final String status;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;
  final String? orderNumber;
  final String? customerName;
  final String? customerEmail;

  factory SupportTicketModel.fromJson(Map<String, dynamic> json) {
    final order = json['orders'] as Map?;
    final profile = json['profiles'] as Map?;
    return SupportTicketModel(
      id: (json['id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      orderId: json['order_id'] as String?,
      subject: (json['subject'] ?? '') as String,
      category: (json['category'] ?? 'order_help') as String,
      status: (json['status'] ?? 'open') as String,
      lastMessageAt: parseDateTime(json['last_message_at']),
      createdAt: parseDateTime(json['created_at']),
      orderNumber: order?['order_number'] as String?,
      customerName: profile?['full_name'] as String?,
      customerEmail: profile?['email'] as String?,
    );
  }
}

class SupportMessageModel {
  const SupportMessageModel({
    required this.id,
    required this.ticketId,
    required this.senderId,
    required this.isStaff,
    required this.message,
    this.attachmentUrl,
    this.createdAt,
  });

  final String id;
  final String ticketId;
  final String senderId;
  final bool isStaff;
  final String message;
  final String? attachmentUrl;
  final DateTime? createdAt;

  factory SupportMessageModel.fromJson(Map<String, dynamic> json) {
    return SupportMessageModel(
      id: (json['id'] ?? '') as String,
      ticketId: (json['ticket_id'] ?? '') as String,
      senderId: (json['sender_id'] ?? '') as String,
      isStaff: (json['is_staff'] ?? false) as bool,
      message: (json['message'] ?? '') as String,
      attachmentUrl: json['attachment_url'] as String?,
      createdAt: parseDateTime(json['created_at']),
    );
  }
}

class AdminAuditLogModel {
  const AdminAuditLogModel({
    required this.id,
    this.actorId,
    this.actorEmail = 'system',
    this.actorRole = 'system',
    required this.action,
    required this.entityType,
    this.entityId,
    this.details = const {},
    this.createdAt,
  });

  final String id;
  final String? actorId;
  final String actorEmail;
  final String actorRole;
  final String action;
  final String entityType;
  final String? entityId;
  final Map<String, dynamic> details;
  final DateTime? createdAt;

  factory AdminAuditLogModel.fromJson(Map<String, dynamic> json) {
    return AdminAuditLogModel(
      id: (json['id'] ?? '') as String,
      actorId: json['actor_id'] as String?,
      actorEmail: (json['actor_email'] ?? 'system') as String,
      actorRole: (json['actor_role'] ?? 'system') as String,
      action: (json['action'] ?? '') as String,
      entityType: (json['entity_type'] ?? '') as String,
      entityId: json['entity_id'] as String?,
      details: json['details'] is Map
          ? Map<String, dynamic>.from(json['details'] as Map)
          : const {},
      createdAt: parseDateTime(json['created_at']),
    );
  }
}
