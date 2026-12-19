import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../services/auth_service.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import 'image_provider_adapter.dart';

/// 100% Free zero-billing provider powered by AI Horde's open public community
/// GPU cluster (documented guest key `'0000000000'`, zero secrets required).
/// Saves outputs locally and persists them into per-user local Creations.
class FreeCommunityImageProvider {
  static const String _submitUrl = 'https://aihorde.net/api/v2/generate/async';
  static const String _statusBaseUrl = 'https://aihorde.net/api/v2/generate/status';
  static const String _guestApiKey = '0000000000';
  static const String _localPrefsPrefix = 'vayu_studio_local_creations_v1_';

  final http.Client _http = http.Client();

  String _historyPrefsKey() {
    final userKey = AuthService.instance.storageUserKey;
    return '$_localPrefsPrefix$userKey';
  }

  Future<List<ImageGenerationRecord>> loadLocalHistory({
    ImageOperationType? filter,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_historyPrefsKey());
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      final items = list
          .map((e) => ImageGenerationRecord.fromJson(e as Map<String, dynamic>))
          .where((r) => filter == null || r.operationType == filter)
          .toList();
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveLocalRecord(ImageGenerationRecord record) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = await loadLocalHistory();
      final updated = [record, ...existing.where((e) => e.id != record.id)]
          .take(40)
          .map((r) => {
                'id': r.id,
                'user_id': r.userId,
                'prompt': r.prompt,
                'negative_prompt': r.negativePrompt,
                'model': r.model,
                'provider': r.provider,
                'operation_type': r.operationType.apiValue,
                'image_path': r.imagePath,
                'output_path': r.outputPath,
                'status': r.status,
                'aspect_ratio': r.aspectRatio,
                'created_at': r.createdAt.toIso8601String(),
                'signed_url': r.signedOutputUrl,
                'signed_source_url': r.signedSourceUrl,
              })
          .toList();
      await prefs.setString(_historyPrefsKey(), jsonEncode(updated));
    } catch (_) {}
  }

  Future<void> deleteLocalRecord(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = await loadLocalHistory();
      final target = existing.where((e) => e.id == id).toList();
      for (final item in target) {
        final localPath = item.outputPath;
        if (localPath != null && !kIsWeb) {
          final f = File(localPath);
          if (await f.exists()) {
            await f.delete().catchError((_) => f);
          }
        }
      }
      final updated = existing
          .where((e) => e.id != id)
          .map((r) => {
                'id': r.id,
                'user_id': r.userId,
                'prompt': r.prompt,
                'negative_prompt': r.negativePrompt,
                'model': r.model,
                'provider': r.provider,
                'operation_type': r.operationType.apiValue,
                'image_path': r.imagePath,
                'output_path': r.outputPath,
                'status': r.status,
                'aspect_ratio': r.aspectRatio,
                'created_at': r.createdAt.toIso8601String(),
                'signed_url': r.signedOutputUrl,
                'signed_source_url': r.signedSourceUrl,
              })
          .toList();
      await prefs.setString(_historyPrefsKey(), jsonEncode(updated));
    } catch (_) {}
  }

  (int, int) _mapDimensions(String aspectRatio) {
    switch (aspectRatio) {
      case '3:4':
        return (512, 704);
      case '4:3':
        return (704, 512);
      case '9:16':
        return (512, 896);
      case '16:9':
        return (896, 512);
      default:
        return (512, 512);
    }
  }

  Future<ImageOperationResult> generate(
    ImageGenerateRequest request, {
    void Function(String status)? onProgress,
  }) {
    final (w, h) = _mapDimensions(request.aspectRatio);
    final styled = request.stylePreset.trim().isNotEmpty
        ? '${request.prompt}, ${request.stylePreset} style, refined details'
        : request.prompt;
    return _submitAndPoll(
      prompt: styled,
      displayPrompt: request.prompt,
      negativePrompt: request.negativePrompt,
      width: w,
      height: h,
      aspectRatio: request.aspectRatio,
      operationType: ImageOperationType.generate,
      n: request.outputCount.clamp(1, 2),
      onProgress: onProgress,
    );
  }

  Future<ImageOperationResult> editWithBytes({
    required Uint8List sourceBytes,
    Uint8List? maskBytes,
    required String prompt,
    String negativePrompt = '',
    required ImageEditMode mode,
    void Function(String status)? onProgress,
  }) {
    final isBg = mode.apiValue.startsWith('bg_');
    final promptFinal = mode == ImageEditMode.bgRemove
        ? 'Clean studio cutout portrait photo'
        : (prompt.trim().isEmpty
            ? 'Preserve exact facial identity, clean enhanced lighting'
            : '$prompt, preserve exact facial identity and natural features');

    return _submitAndPoll(
      prompt: promptFinal,
      displayPrompt:
          mode == ImageEditMode.bgRemove ? 'Remove background' : prompt,
      negativePrompt: negativePrompt,
      width: 512,
      height: 512,
      operationType:
          isBg ? ImageOperationType.background : ImageOperationType.edit,
      sourceBytes: sourceBytes,
      maskBytes: maskBytes,
      postProcessing:
          mode == ImageEditMode.bgRemove ? const ['strip_background'] : null,
      onProgress: onProgress,
    );
  }

  Future<ImageOperationResult> enhanceWithBytes({
    required Uint8List sourceBytes,
    required ImageEnhanceMode mode,
    String prompt = '',
    void Function(String status)? onProgress,
  }) {
    return _submitAndPoll(
      prompt: prompt.isNotEmpty
          ? prompt
          : 'High detail, crisp sharpness, natural balanced lighting & color, preserve exact identity',
      displayPrompt: 'AI Enhance (${mode.label})',
      width: 512,
      height: 512,
      operationType: ImageOperationType.enhance,
      sourceBytes: sourceBytes,
      postProcessing: mode.requiresUpscale
          ? const ['RealESRGAN_x4plus']
          : const ['GFPGAN'],
      onProgress: onProgress,
    );
  }

  Future<ImageOperationResult> _submitAndPoll({
    required String prompt,
    required String displayPrompt,
    String negativePrompt = '',
    required int width,
    required int height,
    String? aspectRatio,
    required ImageOperationType operationType,
    Uint8List? sourceBytes,
    Uint8List? maskBytes,
    List<String>? postProcessing,
    int n = 1,
    void Function(String status)? onProgress,
  }) async {
    onProgress?.call('Connecting to Free Community AI GPUs (No billing)...');
    final combinedPrompt = negativePrompt.trim().isNotEmpty
        ? '$prompt ### ${negativePrompt.trim()}'
        : prompt;

    final body = <String, dynamic>{
      'prompt': combinedPrompt,
      'nsfw': false,
      'params': {
        'width': width,
        'height': height,
        'steps': 18,
        'n': n,
        if (sourceBytes != null) 'denoising_strength': 0.45,
        if (postProcessing != null && postProcessing.isNotEmpty)
          'post_processing': postProcessing,
      },
      if (sourceBytes != null) 'source_image': base64Encode(sourceBytes),
      if (sourceBytes != null)
        'source_processing': maskBytes != null ? 'inpainting' : 'img2img',
      if (maskBytes != null) 'source_mask': base64Encode(maskBytes),
    };

    final subResp = await _http
        .post(
          Uri.parse(_submitUrl),
          headers: const {
            'Content-Type': 'application/json',
            'apikey': _guestApiKey,
            'Client-Agent': 'VAYU:1.0:android',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));

    if (subResp.statusCode < 200 || subResp.statusCode >= 300) {
      throw ImageStudioApiException(
        code: 'free_provider_error',
        message: 'Free AI queue rejected request (${subResp.statusCode}).',
        statusCode: subResp.statusCode,
      );
    }

    final subJson = jsonDecode(subResp.body) as Map<String, dynamic>;
    final jobId = subJson['id']?.toString();
    if (jobId == null || jobId.isEmpty) {
      throw const ImageStudioApiException(
        code: 'free_provider_error',
        message: 'Free AI queue did not return a job ID.',
      );
    }

    final results = <ImageGenerationRecord>[];
    for (int poll = 0; poll < 75; poll++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      final stResp = await _http
          .get(Uri.parse('$_statusBaseUrl/$jobId'))
          .timeout(const Duration(seconds: 15));
      if (stResp.statusCode < 200 || stResp.statusCode >= 300) continue;

      final st = jsonDecode(stResp.body) as Map<String, dynamic>;
      final waitSecs = (st['wait_time'] as num?)?.toInt() ?? 0;
      final qPos = (st['queue_position'] as num?)?.toInt() ?? 0;
      final processing = (st['processing'] as num?)?.toInt() ?? 0;

      if (processing > 0) {
        onProgress?.call('Free GPU is rendering your image now...');
      } else {
        onProgress?.call(
          'Free AI Queue #$qPos • Est. ~${waitSecs}s (Zero billing)',
        );
      }

      if (st['faulted'] == true) {
        throw const ImageStudioApiException(
          code: 'free_provider_faulted',
          message: 'Free AI worker failed this job. Please retry.',
        );
      }

      if (st['done'] == true) {
        final gens = (st['generations'] as List<dynamic>? ?? []);
        for (int i = 0; i < gens.length; i++) {
          final gen = gens[i] as Map<String, dynamic>;
          final imgData = gen['img']?.toString() ?? '';
          final modelName =
              gen['model']?.toString() ?? 'aihorde-community';
          if (imgData.isEmpty) continue;

          Uint8List? rawBytes;
          if (imgData.startsWith('http')) {
            final dl = await _http
                .get(Uri.parse(imgData))
                .timeout(const Duration(seconds: 25));
            if (dl.statusCode >= 200 && dl.statusCode < 300) {
              rawBytes = dl.bodyBytes;
            }
          } else {
            rawBytes = base64Decode(imgData);
          }

          if (rawBytes == null || rawBytes.isEmpty) continue;
          final recId =
              '${DateTime.now().microsecondsSinceEpoch}_$i';
          final savedPath = await _persistLocalImage(recId, rawBytes);
          final record = ImageGenerationRecord(
            id: recId,
            userId: AuthService.instance.storageUserKey,
            prompt: displayPrompt,
            negativePrompt:
                negativePrompt.trim().isEmpty ? null : negativePrompt.trim(),
            model: modelName,
            provider: 'aihorde',
            operationType: operationType,
            imagePath: '',
            outputPath: savedPath,
            status: 'completed',
            aspectRatio: aspectRatio,
            createdAt: DateTime.now(),
            signedOutputUrl: savedPath,
          );
          await _saveLocalRecord(record);
          results.add(record);
        }
        break;
      }
    }

    if (results.isEmpty) {
      throw const ImageStudioApiException(
        code: 'free_queue_timeout',
        message:
            'Free community queue took too long (>3 min). For 3-second free generation with zero billing card, add free Cloudflare Workers AI keys to Supabase Edge Functions.',
      );
    }

    return ImageOperationResult(outputs: results);
  }

  Future<String> _persistLocalImage(String id, Uint8List bytes) async {
    if (kIsWeb) {
      return 'data:image/webp;base64,${base64Encode(bytes)}';
    }
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}${Platform.pathSeparator}vayu_studio_outputs');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    final file = File('${folder.path}${Platform.pathSeparator}$id.webp');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  void dispose() {
    _http.close();
  }
}
