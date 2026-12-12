import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/app_exception.dart';
import '../models/support_and_returns.dart';

class SupportRepository {
  SupportRepository(this._client);

  final SupabaseClient _client;

  // -------------------------------------------------------------------------
  // RETURN / REFUND REQUESTS
  // -------------------------------------------------------------------------
  Future<ReturnRequestModel?> fetchReturnRequestForOrder(String orderId) async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final data = await _client
          .from('return_requests')
          .select('*, orders(order_number, total_amount)')
          .eq('order_id', orderId)
          .maybeSingle();
      if (data == null) return null;
      return ReturnRequestModel.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<ReturnRequestModel> submitReturnRequest({
    required String orderId,
    required String reason,
    String details = '',
    List<String> photoUrls = const [],
    String refundDestination = 'wallet',
  }) async {
    try {
      final res = await _client.rpc(
        'submit_return_request',
        params: {
          'p_order_id': orderId,
          'p_reason': reason.trim(),
          'p_details': details.trim(),
          'p_photo_urls': photoUrls,
          'p_refund_destination': refundDestination,
        },
      );
      return ReturnRequestModel.fromJson(Map<String, dynamic>.from(res as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<ReturnRequestModel>> adminFetchAllReturnRequests() async {
    try {
      final data = await _client
          .from('return_requests')
          .select('*, orders(order_number, total_amount), profiles!return_requests_user_id_fkey(full_name, email)')
          .order('created_at', ascending: false);
      return (data as List)
          .map((e) => ReturnRequestModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> adminResolveReturnRequest({
    required String requestId,
    required String action,
    String? adminNote,
  }) async {
    try {
      await _client.rpc(
        'admin_resolve_return_request',
        params: {
          'p_request_id': requestId,
          'p_action': action,
          'p_admin_note': adminNote?.trim().isEmpty == true ? null : adminNote?.trim(),
        },
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // CUSTOMER SUPPORT TICKETS & REALTIME CHAT
  // -------------------------------------------------------------------------
  Future<List<SupportTicketModel>> fetchMyTickets() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    try {
      final data = await _client
          .from('support_tickets')
          .select('*, orders(order_number)')
          .eq('user_id', user.id)
          .order('last_message_at', ascending: false);
      return (data as List)
          .map((e) => SupportTicketModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<SupportTicketModel>> adminFetchAllTickets() async {
    try {
      final data = await _client
          .from('support_tickets')
          .select('*, orders(order_number), profiles!support_tickets_user_id_fkey(full_name, email)')
          .order('last_message_at', ascending: false);
      return (data as List)
          .map((e) => SupportTicketModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Stream<List<SupportMessageModel>> watchTicketMessages(String ticketId) {
    return _client
        .from('support_messages')
        .stream(primaryKey: ['id'])
        .eq('ticket_id', ticketId)
        .order('created_at', ascending: true)
        .map(
          (rows) => rows
              .map((e) => SupportMessageModel.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
        );
  }

  Future<SupportTicketModel> createTicket({
    required String subject,
    required String initialMessage,
    String category = 'order_help',
    String? orderId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('Please sign in to create a support ticket.');
    }
    try {
      final ticket = await _client
          .from('support_tickets')
          .insert({
            'user_id': user.id,
            'order_id': orderId,
            'subject': subject.trim(),
            'category': category,
            'status': 'open',
          })
          .select('*, orders(order_number)')
          .single();

      await _client.from('support_messages').insert({
        'ticket_id': ticket['id'],
        'sender_id': user.id,
        'is_staff': false,
        'message': initialMessage.trim(),
      });

      return SupportTicketModel.fromJson(Map<String, dynamic>.from(ticket));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> sendMessage({
    required String ticketId,
    required String message,
    bool isStaff = false,
    String? attachmentUrl,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AppException('Please sign in to send a message.');
    }
    final clean = message.trim();
    if (clean.isEmpty) {
      throw const AppException('Message cannot be empty.');
    }
    try {
      await _client.from('support_messages').insert({
        'ticket_id': ticketId,
        'sender_id': user.id,
        'is_staff': isStaff,
        'message': clean,
        'attachment_url': attachmentUrl,
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> updateTicketStatus({
    required String ticketId,
    required String status,
  }) async {
    try {
      await _client
          .from('support_tickets')
          .update({'status': status})
          .eq('id', ticketId);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  // -------------------------------------------------------------------------
  // ADMIN AUDIT LOGS
  // -------------------------------------------------------------------------
  Future<List<AdminAuditLogModel>> adminFetchAuditLogs({
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      final data = await _client
          .from('admin_audit_logs')
          .select()
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
      return (data as List)
          .map((e) => AdminAuditLogModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
