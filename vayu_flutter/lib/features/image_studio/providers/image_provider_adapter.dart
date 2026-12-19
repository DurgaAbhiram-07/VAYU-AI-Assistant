import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';

class ImageOperationResult {
  final List<ImageGenerationRecord> outputs;
  final String? warning;

  const ImageOperationResult({
    required this.outputs,
    this.warning,
  });

  ImageGenerationRecord get primary => outputs.first;
}

class ImageStudioApiException implements Exception {
  final String code;
  final String message;
  final int? statusCode;

  const ImageStudioApiException({
    required this.code,
    required this.message,
    this.statusCode,
  });

  @override
  String toString() => message;
}

class ModelCatalogSnapshot {
  final List<ImageModelInfo> models;
  final Map<String, bool> providers;

  const ModelCatalogSnapshot({
    required this.models,
    required this.providers,
  });
}

/// Provider-independent abstraction so image providers or transport implementations
/// can be swapped or extended without rewriting Image Studio UI.
abstract class ImageProviderInterface {
  String get providerId;
  Future<ModelCatalogSnapshot> fetchModels();
  Future<ImageOperationResult> generate(ImageGenerateRequest request);
  Future<ImageOperationResult> edit(ImageEditRequest request);
  Future<ImageOperationResult> enhance(ImageEnhanceRequest request);
  Future<ImageGenerationRecord> getGenerationStatus(String generationId);
}

class SupabaseEdgeImageProvider implements ImageProviderInterface {
  final SupabaseClient Function() _clientResolver;

  SupabaseEdgeImageProvider({SupabaseClient Function()? clientResolver})
      : _clientResolver = clientResolver ?? (() => Supabase.instance.client);

  @override
  String get providerId => 'supabase-edge-router';

  SupabaseClient get _client => _clientResolver();

  ImageStudioApiException _mapFunctionError(FunctionException e) {
    final details = e.details;
    if (details is Map) {
      final errObj = details['error'];
      if (errObj is Map) {
        return ImageStudioApiException(
          code: (errObj['code'] ?? 'api_error').toString(),
          message: (errObj['message'] ?? e.reasonPhrase ?? 'Request failed.')
              .toString(),
          statusCode: e.status,
        );
      }
      if (details['message'] != null) {
        return ImageStudioApiException(
          code: (details['code'] ?? 'api_error').toString(),
          message: details['message'].toString(),
          statusCode: e.status,
        );
      }
    }
    if (e.status == 404) {
      return const ImageStudioApiException(
        code: 'edge_function_not_deployed',
        message:
            'Image Studio backend Edge Functions are not deployed on Supabase yet.',
        statusCode: 404,
      );
    }
    if (e.status == 401) {
      return const ImageStudioApiException(
        code: 'unauthorized',
        message: 'Session expired. Please sign out and sign in again.',
        statusCode: 401,
      );
    }
    return ImageStudioApiException(
      code: 'edge_error',
      message: e.reasonPhrase ?? 'Image Studio request failed.',
      statusCode: e.status,
    );
  }

  Future<Map<String, dynamic>> _invoke(
    String functionName, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final res = await _client.functions.invoke(
        functionName,
        body: body ?? const <String, dynamic>{},
      );
      if (res.data is Map<String, dynamic>) {
        final data = res.data as Map<String, dynamic>;
        if (data['error'] is Map) {
          final err = data['error'] as Map;
          throw ImageStudioApiException(
            code: (err['code'] ?? 'api_error').toString(),
            message: (err['message'] ?? 'Request failed').toString(),
            statusCode: res.status,
          );
        }
        return data;
      }
      return const <String, dynamic>{};
    } on FunctionException catch (e) {
      throw _mapFunctionError(e);
    }
  }

  @override
  Future<ModelCatalogSnapshot> fetchModels() async {
    final data = await _invoke('get-image-models');
    final modelsRaw = (data['models'] as List<dynamic>? ?? []);
    final providersRaw =
        (data['providers'] as Map<String, dynamic>? ?? const {});
    return ModelCatalogSnapshot(
      models: modelsRaw
          .map((e) => ImageModelInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
      providers: providersRaw.map((k, v) => MapEntry(k, v == true)),
    );
  }

  @override
  Future<ImageOperationResult> generate(ImageGenerateRequest request) async {
    final data = await _invoke('generate-image', body: request.toPayload());
    final rawOutputs = (data['outputs'] as List<dynamic>?);
    final records = <ImageGenerationRecord>[];

    if (rawOutputs != null && rawOutputs.isNotEmpty) {
      for (final item in rawOutputs) {
        records.add(_recordFromFunctionPayload(
          item as Map<String, dynamic>,
          prompt: request.prompt,
          negativePrompt: request.negativePrompt,
          aspectRatio: request.aspectRatio,
          operationType: ImageOperationType.generate,
        ));
      }
    } else if (data['generation'] is Map<String, dynamic>) {
      records.add(_recordFromFunctionPayload(
        data['generation'] as Map<String, dynamic>,
        prompt: request.prompt,
        negativePrompt: request.negativePrompt,
        aspectRatio: request.aspectRatio,
        operationType: ImageOperationType.generate,
      ));
    }

    if (records.isEmpty) {
      throw const ImageStudioApiException(
        code: 'empty_response',
        message: 'No generated images returned from backend.',
      );
    }
    return ImageOperationResult(outputs: records);
  }

  @override
  Future<ImageOperationResult> edit(ImageEditRequest request) async {
    final data = await _invoke('edit-image', body: request.toPayload());
    final gen = data['generation'] as Map<String, dynamic>?;
    if (gen == null) {
      throw const ImageStudioApiException(
        code: 'empty_response',
        message: 'No edited image returned from backend.',
      );
    }
    return ImageOperationResult(
      outputs: [
        _recordFromFunctionPayload(
          gen,
          prompt: request.prompt,
          negativePrompt: request.negativePrompt,
          operationType: request.mode.apiValue.startsWith('bg_')
              ? ImageOperationType.background
              : ImageOperationType.edit,
        ),
      ],
    );
  }

  @override
  Future<ImageOperationResult> enhance(ImageEnhanceRequest request) async {
    final data = await _invoke('enhance-image', body: request.toPayload());
    final gen = data['generation'] as Map<String, dynamic>?;
    if (gen == null) {
      throw const ImageStudioApiException(
        code: 'empty_response',
        message: 'No enhanced image returned from backend.',
      );
    }
    return ImageOperationResult(
      outputs: [
        _recordFromFunctionPayload(
          gen,
          prompt: 'AI Enhance (${request.mode.label})',
          operationType: ImageOperationType.enhance,
        ),
      ],
    );
  }

  @override
  Future<ImageGenerationRecord> getGenerationStatus(String generationId) async {
    final data = await _invoke(
      'get-generation-status',
      body: {'id': generationId},
    );
    final gen = data['generation'] as Map<String, dynamic>?;
    if (gen == null) {
      throw const ImageStudioApiException(
        code: 'not_found',
        message: 'Generation record not found.',
      );
    }
    return ImageGenerationRecord.fromJson(gen);
  }

  ImageGenerationRecord _recordFromFunctionPayload(
    Map<String, dynamic> gen, {
    required String prompt,
    String? negativePrompt,
    String? aspectRatio,
    required ImageOperationType operationType,
  }) {
    final userId = _client.auth.currentUser?.id ?? '';
    return ImageGenerationRecord(
      id: (gen['id'] ?? '').toString(),
      userId: (gen['user_id'] ?? userId).toString(),
      prompt: (gen['prompt'] ?? prompt).toString(),
      negativePrompt: negativePrompt?.isEmpty == true ? null : negativePrompt,
      model: (gen['model'] ?? '').toString(),
      provider: (gen['provider'] ?? '').toString(),
      operationType: gen['operation_type'] != null
          ? ImageOperationType.fromApi(gen['operation_type'].toString())
          : operationType,
      imagePath: (gen['image_path'] ?? '').toString(),
      outputPath: gen['output_path']?.toString(),
      status: (gen['status'] ?? 'completed').toString(),
      aspectRatio: gen['aspect_ratio']?.toString() ?? aspectRatio,
      createdAt: DateTime.tryParse((gen['created_at'] ?? '').toString()) ??
          DateTime.now(),
      signedOutputUrl: gen['signed_url']?.toString(),
      signedSourceUrl: gen['signed_source_url']?.toString(),
    );
  }
}
