import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ImageExportService {
  static const MethodChannel _deviceChannel =
      MethodChannel('com.vayu.assistant/device');

  Future<Uint8List> downloadImageBytes(String signedUrl) async {
    if (signedUrl.startsWith('data:image/')) {
      return base64Decode(signedUrl.split(',').last);
    }
    if (!signedUrl.startsWith('http://') && !signedUrl.startsWith('https://')) {
      final f = File(signedUrl);
      if (await f.exists()) {
        return f.readAsBytes();
      }
      throw Exception('Local image file not found.');
    }

    final resp = await http
        .get(Uri.parse(signedUrl))
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode < 200 || resp.statusCode >= 300 || resp.bodyBytes.isEmpty) {
      throw Exception('Failed to download image (HTTP ${resp.statusCode}).');
    }
    return resp.bodyBytes;
  }

  Future<String> saveToDevice(
    String signedUrl, {
    String? preferredFileName,
  }) async {
    final bytes = await downloadImageBytes(signedUrl);
    final fileName = preferredFileName ??
        'vayu_studio_${DateTime.now().millisecondsSinceEpoch}.png';

    if (!kIsWeb && Platform.isAndroid) {
      final saved = await _deviceChannel.invokeMethod<bool>(
        'saveImageToGallery',
        <String, dynamic>{
          'bytes': bytes,
          'fileName': fileName,
          'mimeType': 'image/png',
        },
      );
      if (saved == true) {
        return 'Saved to Pictures/VAYU Studio/$fileName';
      }
    }

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'image/png', name: fileName)],
        ),
      );
      return 'Downloaded / shared $fileName';
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes);
    return 'Saved to ${file.path}';
  }

  Future<void> shareImage(
    String signedUrl, {
    String? caption,
  }) async {
    final bytes = await downloadImageBytes(signedUrl);
    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'image/png',
              name: 'vayu_share_${DateTime.now().millisecondsSinceEpoch}.png',
            ),
          ],
          text: caption,
        ),
      );
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final file = File(
      '${tempDir.path}${Platform.pathSeparator}vayu_share_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: caption,
      ),
    );
  }

  Future<bool> setAsWallpaper(String signedUrl) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final bytes = await downloadImageBytes(signedUrl);
    final ok = await _deviceChannel.invokeMethod<bool>(
      'setWallpaper',
      <String, dynamic>{'bytes': bytes},
    );
    return ok == true;
  }
}
