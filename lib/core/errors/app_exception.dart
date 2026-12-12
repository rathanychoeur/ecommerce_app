import 'package:supabase_flutter/supabase_flutter.dart';

/// Unified application exception translating Supabase/Auth/Network errors
/// into safe, user-friendly messages without leaking internal details.
class AppException implements Exception {
  const AppException(this.message, {this.code, this.originalError});

  final String message;
  final String? code;
  final Object? originalError;

  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      return AppException(error.message, code: error.statusCode, originalError: error);
    }
    if (error is PostgrestException) {
      return AppException(
        _friendlyPostgrestMessage(error),
        code: error.code,
        originalError: error,
      );
    }
    if (error is StorageException) {
      return AppException(error.message, code: error.statusCode, originalError: error);
    }
    if (error is FunctionException) {
      return AppException(
        error.details?.toString() ?? 'Server function error.',
        code: error.status.toString(),
        originalError: error,
      );
    }
    return AppException(error.toString(), originalError: error);
  }

  static String _friendlyPostgrestMessage(PostgrestException error) {
    final msg = error.message;
    if (msg.contains('Insufficient stock')) return msg;
    if (msg.contains('Unauthorized')) return msg;
    if (msg.contains('duplicate key')) {
      return 'A record with this unique value already exists.';
    }
    if (msg.contains('row-level security')) {
      return 'You do not have permission to perform this action.';
    }
    return msg.isNotEmpty ? msg : 'Database request failed.';
  }

  @override
  String toString() => message;
}
