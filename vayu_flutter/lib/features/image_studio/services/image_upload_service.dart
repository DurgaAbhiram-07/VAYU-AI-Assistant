import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/image_provider_adapter.dart';

class ValidatedSourceUpload {
  final String storagePath;
  final String mimeType;
  final int sizeBytes;

  const ValidatedSourceUpload({
    required this.storagePath,
    required this.mimeType,
    required this.sizeBytes,
  });
}

class ImageUploadService {
  static const int maxUploadBytes = 12 * 1024 * 1024;
  static const String bucketName = 'ai-images';

  final SupabaseClient Function() _clientResolver;

  ImageUploadService({SupabaseClient Function()? clientResolver})
      : _clientResolver = clientResolver ?? (() => Supabase.instance.client);

  String detectImageMimeType(Uint8List bytes, {String? fileName}) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    final lower = (fileName ?? '').toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    throw const ImageStudioApiException(
      code: 'invalid_file_type',
      message: 'Only PNG, JPEG, or WebP images are supported.',
    );
  }

  Future<ValidatedSourceUpload> uploadSourceImage(
    Uint8List bytes, {
    String? fileName,
  }) async {
    if (bytes.isEmpty) {
      throw const ImageStudioApiException(
        code: 'empty_file',
        message: 'Selected image is empty.',
      );
    }
    if (bytes.length > maxUploadBytes) {
      throw const ImageStudioApiException(
        code: 'file_too_large',
        message: 'Image exceeds the 12 MB upload limit. Please select a smaller photo.',
      );
    }

    final mime = detectImageMimeType(bytes, fileName: fileName);
    final client = _clientResolver();
    final user = client.auth.currentUser;
    if (user == null) {
      throw const ImageStudioApiException(
        code: 'unauthorized',
        message: 'Please sign in to upload and edit images.',
      );
    }

    final ext = mime == 'image/png'
        ? 'png'
        : mime == 'image/webp'
            ? 'webp'
            : 'jpg';
    final path =
        '${user.id}/sources/${DateTime.now().microsecondsSinceEpoch}.$ext';

    await client.storage.from(bucketName).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: true),
        );

    return ValidatedSourceUpload(
      storagePath: path,
      mimeType: mime,
      sizeBytes: bytes.length,
    );
  }
}
