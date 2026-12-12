import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../core/constants/app_constants.dart';
import '../core/errors/app_exception.dart';

class UploadedImageResult {
  const UploadedImageResult({
    required this.storagePath,
    required this.publicUrl,
  });

  final String storagePath;
  final String publicUrl;
}

/// Cross-platform (Web + Mobile) Supabase Storage upload helper using byte arrays.
class SupabaseStorageService {
  SupabaseStorageService(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<UploadedImageResult> uploadProductImage({
    required String productId,
    required XFile file,
  }) async {
    try {
      final bytes = await file.readAsBytes();
      final ext = _extractExtension(file.name);
      final path = 'products/$productId/${_uuid.v4()}.$ext';
      return await _uploadBytes(
        bucket: AppConstants.productImagesBucket,
        path: path,
        bytes: bytes,
        ext: ext,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<UploadedImageResult> uploadBannerImage({
    required int bannerId,
    required XFile file,
  }) async {
    try {
      final bytes = await file.readAsBytes();
      final ext = _extractExtension(file.name);
      final path = 'banners/banner_${bannerId}_${_uuid.v4()}.$ext';
      return await _uploadBytes(
        bucket: AppConstants.productImagesBucket,
        path: path,
        bytes: bytes,
        ext: ext,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<UploadedImageResult> uploadAvatar({
    required String userId,
    required XFile file,
  }) async {
    try {
      final bytes = await file.readAsBytes();
      final ext = _extractExtension(file.name);
      final path = '$userId/avatar_${_uuid.v4()}.$ext';
      return await _uploadBytes(
        bucket: AppConstants.avatarsBucket,
        path: path,
        bytes: bytes,
        ext: ext,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<UploadedImageResult> uploadCustomerPhoto({
    required String userId,
    required String folder,
    required XFile file,
  }) async {
    try {
      final bytes = await file.readAsBytes();
      final ext = _extractExtension(file.name);
      final path = '$userId/$folder/${_uuid.v4()}.$ext';
      return await _uploadBytes(
        bucket: AppConstants.userUploadsBucket,
        path: path,
        bytes: bytes,
        ext: ext,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> deleteProductImage(String storagePath) async {
    try {
      await _client.storage
          .from(AppConstants.productImagesBucket)
          .remove([storagePath]);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<UploadedImageResult> _uploadBytes({
    required String bucket,
    required String path,
    required Uint8List bytes,
    required String ext,
  }) async {
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: true),
        );

    final url = _client.storage.from(bucket).getPublicUrl(path);
    return UploadedImageResult(storagePath: path, publicUrl: url);
  }

  String _extractExtension(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'png';
    if (lower.endsWith('.webp')) return 'webp';
    return 'jpg';
  }
}
