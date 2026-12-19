import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/image_generation_record.dart';
import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import '../providers/free_community_image_provider.dart';
import '../providers/image_provider_adapter.dart';
import '../providers/model_registry.dart';
import '../providers/model_router.dart';
import '../repositories/image_history_repository.dart';
import '../services/image_editing_service.dart';
import '../services/image_enhancement_service.dart';
import '../services/image_export_service.dart';
import '../services/image_generation_service.dart';
import '../services/image_upload_service.dart';

enum StudioStage { idle, loadingModels, uploading, generating, saving }

class ImageStudioController extends ChangeNotifier {
  final ImageProviderInterface _provider;
  final FreeCommunityImageProvider _freeProvider;
  final bool allowClientFreeFallback;
  final ModelRegistry registry = ModelRegistry();
  late final ModelRouter router;
  late final ImageGenerationService _generationService;
  late final ImageEditingService _editingService;
  late final ImageEnhancementService _enhancementService;
  final ImageUploadService _uploadService;
  final ImageHistoryRepository _historyRepo;
  final ImageExportService exportService;

  ImageStudioController({
    ImageProviderInterface? provider,
    FreeCommunityImageProvider? freeProvider,
    this.allowClientFreeFallback = true,
    ImageUploadService? uploadService,
    ImageHistoryRepository? historyRepository,
    ImageExportService? exportService,
  })  : _provider = provider ?? SupabaseEdgeImageProvider(),
        _freeProvider = freeProvider ?? FreeCommunityImageProvider(),
        _uploadService = uploadService ?? ImageUploadService(),
        _historyRepo = historyRepository ?? ImageHistoryRepository(),
        exportService = exportService ?? ImageExportService() {
    router = ModelRouter(registry);
    _generationService =
        ImageGenerationService(provider: _provider, router: router);
    _editingService = ImageEditingService(provider: _provider, router: router);
    _enhancementService =
        ImageEnhancementService(provider: _provider, router: router);
  }

  StudioStage _stage = StudioStage.idle;
  String? _statusMessage;
  String? _errorMessage;
  bool _modelsLoaded = false;

  List<ImageGenerationRecord> _latestOutputs = const [];
  ImageGenerationRecord? _latestBeforeAfterRecord;

  List<ImageGenerationRecord> _history = const [];
  ImageOperationType? _historyFilter;
  int _historyPage = 0;
  bool _historyHasMore = false;
  bool _historyLoading = false;
  bool _disposed = false;

  StudioStage get stage => _stage;
  bool get isBusy =>
      _stage == StudioStage.uploading ||
      _stage == StudioStage.generating ||
      _stage == StudioStage.saving;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  bool get modelsLoaded => _modelsLoaded;

  List<ImageGenerationRecord> get latestOutputs =>
      List.unmodifiable(_latestOutputs);
  ImageGenerationRecord? get latestBeforeAfterRecord => _latestBeforeAfterRecord;

  List<ImageGenerationRecord> get history => List.unmodifiable(_history);
  ImageOperationType? get historyFilter => _historyFilter;
  bool get historyHasMore => _historyHasMore;
  bool get historyLoading => _historyLoading;

  void clearFeedback() {
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();
  }

  Future<void> initialize() async {
    await Future.wait([
      refreshModels(),
      loadHistory(reset: true),
    ]);
  }

  Future<void> refreshModels() async {
    if (_disposed) return;
    _stage = StudioStage.loadingModels;
    _safeNotify();
    try {
      final snap = await _provider.fetchModels();
      registry.updateFromBackend(snap.models, snap.providers);
      _modelsLoaded = true;
      _errorMessage = null;
    } on ImageStudioApiException catch (e) {
      _modelsLoaded = true;
      // Keep free zero-billing AI Horde active cleanly if Edge Functions aren't deployed yet
      if (e.code == 'edge_function_not_deployed' || e.statusCode == 404) {
        _errorMessage = null;
      } else {
        _errorMessage = e.message;
      }
    } catch (_) {
      _modelsLoaded = true;
    } finally {
      _stage = StudioStage.idle;
      _safeNotify();
    }
  }

  bool _shouldUseFreeFallback(Object err, String requestedModelId) {
    if (!allowClientFreeFallback) return false;
    final canAutoFallback =
        requestedModelId == 'auto' || requestedModelId == 'aihorde-community';
    if (!canAutoFallback) return false;

    if (err is ImageStudioApiException) {
      return err.code == 'edge_function_not_deployed' ||
          err.code == 'provider_not_configured' ||
          err.code == 'rate_limited' ||
          err.code == 'insufficient_credits' ||
          err.code == 'unauthorized' ||
          err.statusCode == 404 ||
          err.statusCode == 402 ||
          err.statusCode == 429;
    }
    return true;
  }

  Future<void> generateImage(ImageGenerateRequest request) async {
    if (isBusy) return;
    _errorMessage = null;
    _statusMessage = 'Generating image...';
    _stage = StudioStage.generating;
    _safeNotify();

    try {
      ImageOperationResult res;
      if (request.modelId == 'aihorde-community' && allowClientFreeFallback) {
        res = await _freeProvider.generate(
          request,
          onProgress: (msg) {
            _statusMessage = msg;
            _safeNotify();
          },
        );
      } else {
        try {
          res = await _generationService.generate(request);
        } catch (err) {
          if (_shouldUseFreeFallback(err, request.modelId)) {
            res = await _freeProvider.generate(
              request,
              onProgress: (msg) {
                _statusMessage = msg;
                _safeNotify();
              },
            );
          } else {
            rethrow;
          }
        }
      }
      if (_disposed) return;
      _latestOutputs = res.outputs;
      _statusMessage =
          'Generated ${res.outputs.length} image(s) via ${res.primary.model}';
      _history = [res.outputs.first, ..._history];
    } on ImageStudioApiException catch (e) {
      _errorMessage = e.message;
      _statusMessage = null;
    } catch (e) {
      _errorMessage = 'Image generation failed: $e';
      _statusMessage = null;
    } finally {
      _stage = StudioStage.idle;
      _safeNotify();
    }
  }

  Future<void> runEdit({
    required Uint8List sourceBytes,
    String? sourceFileName,
    Uint8List? maskBytes,
    Uint8List? backgroundBytes,
    required String prompt,
    String negativePrompt = '',
    required ImageEditMode mode,
    String modelId = 'auto',
  }) async {
    if (isBusy) return;
    _errorMessage = null;
    _statusMessage = 'Preparing image edit...';
    _stage = StudioStage.uploading;
    _safeNotify();

    try {
      ImageOperationResult res;
      if (modelId == 'aihorde-community' && allowClientFreeFallback) {
        _stage = StudioStage.generating;
        _safeNotify();
        res = await _freeProvider.editWithBytes(
          sourceBytes: sourceBytes,
          maskBytes: maskBytes,
          prompt: prompt,
          negativePrompt: negativePrompt,
          mode: mode,
          onProgress: (msg) {
            _statusMessage = msg;
            _safeNotify();
          },
        );
      } else {
        try {
          final srcUpload = await _uploadService.uploadSourceImage(
            sourceBytes,
            fileName: sourceFileName,
          );
          String? bgPath;
          if (backgroundBytes != null) {
            final bgUpload = await _uploadService.uploadSourceImage(
              backgroundBytes,
              fileName: 'background.jpg',
            );
            bgPath = bgUpload.storagePath;
          }

          if (_disposed) return;
          _statusMessage =
              'Applying ${mode.label} with identity preservation...';
          _stage = StudioStage.generating;
          _safeNotify();

          final maskB64 = maskBytes != null ? base64Encode(maskBytes) : null;
          res = await _editingService.edit(
            ImageEditRequest(
              imagePath: srcUpload.storagePath,
              prompt: prompt,
              negativePrompt: negativePrompt,
              modelId: modelId,
              mode: mode,
              maskBase64: maskB64,
              backgroundImagePath: bgPath,
            ),
          );
        } catch (err) {
          if (_shouldUseFreeFallback(err, modelId)) {
            _stage = StudioStage.generating;
            _safeNotify();
            res = await _freeProvider.editWithBytes(
              sourceBytes: sourceBytes,
              maskBytes: maskBytes,
              prompt: prompt,
              negativePrompt: negativePrompt,
              mode: mode,
              onProgress: (msg) {
                _statusMessage = msg;
                _safeNotify();
              },
            );
          } else {
            rethrow;
          }
        }
      }

      if (_disposed) return;
      _latestBeforeAfterRecord = res.primary;
      _statusMessage = 'Completed with ${res.primary.model}';
      _history = [res.primary, ..._history];
    } on ImageStudioApiException catch (e) {
      _errorMessage = e.message;
      _statusMessage = null;
    } catch (e) {
      _errorMessage = 'Image editing failed: $e';
      _statusMessage = null;
    } finally {
      _stage = StudioStage.idle;
      _safeNotify();
    }
  }

  Future<void> runEnhance({
    required Uint8List sourceBytes,
    String? sourceFileName,
    required ImageEnhanceMode mode,
    String prompt = '',
    String modelId = 'auto',
  }) async {
    if (isBusy) return;
    _errorMessage = null;
    _statusMessage = 'Preparing photo enhancement...';
    _stage = StudioStage.uploading;
    _safeNotify();

    try {
      ImageOperationResult res;
      if (modelId == 'aihorde-community' && allowClientFreeFallback) {
        _stage = StudioStage.generating;
        _safeNotify();
        res = await _freeProvider.enhanceWithBytes(
          sourceBytes: sourceBytes,
          mode: mode,
          prompt: prompt,
          onProgress: (msg) {
            _statusMessage = msg;
            _safeNotify();
          },
        );
      } else {
        try {
          final srcUpload = await _uploadService.uploadSourceImage(
            sourceBytes,
            fileName: sourceFileName,
          );
          if (_disposed) return;

          _statusMessage = 'Running ${mode.label}...';
          _stage = StudioStage.generating;
          _safeNotify();

          res = await _enhancementService.enhance(
            ImageEnhanceRequest(
              imagePath: srcUpload.storagePath,
              mode: mode,
              prompt: prompt,
              modelId: modelId,
            ),
          );
        } catch (err) {
          if (_shouldUseFreeFallback(err, modelId)) {
            _stage = StudioStage.generating;
            _safeNotify();
            res = await _freeProvider.enhanceWithBytes(
              sourceBytes: sourceBytes,
              mode: mode,
              prompt: prompt,
              onProgress: (msg) {
                _statusMessage = msg;
                _safeNotify();
              },
            );
          } else {
            rethrow;
          }
        }
      }

      if (_disposed) return;
      _latestBeforeAfterRecord = res.primary;
      _statusMessage = 'Enhanced with ${res.primary.model}';
      _history = [res.primary, ..._history];
    } on ImageStudioApiException catch (e) {
      _errorMessage = e.message;
      _statusMessage = null;
    } catch (e) {
      _errorMessage = 'Image enhancement failed: $e';
      _statusMessage = null;
    } finally {
      _stage = StudioStage.idle;
      _safeNotify();
    }
  }

  Future<ImageGenerationRecord?> pollStatus(String generationId) async {
    try {
      return await _provider.getGenerationStatus(generationId);
    } catch (_) {
      return null;
    }
  }

  Future<void> loadHistory({
    bool reset = false,
    ImageOperationType? filter,
  }) async {
    if (_historyLoading || _disposed) return;
    if (reset) {
      _historyPage = 0;
      _historyFilter = filter;
    } else if (!_historyHasMore) {
      return;
    }

    _historyLoading = true;
    _safeNotify();
    try {
      final page = await _historyRepo.fetchHistory(
        page: _historyPage,
        filter: _historyFilter,
      );
      if (_disposed) return;
      _history = reset ? page.items : [..._history, ...page.items];
      _historyHasMore = page.hasMore;
      _historyPage++;
    } catch (_) {
      // Leave current list intact if offline
    } finally {
      _historyLoading = false;
      _safeNotify();
    }
  }

  Future<void> deleteCreation(ImageGenerationRecord record) async {
    await _historyRepo.deleteCreation(record);
    if (_disposed) return;
    _history = _history.where((item) => item.id != record.id).toList();
    _latestOutputs =
        _latestOutputs.where((item) => item.id != record.id).toList();
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _freeProvider.dispose();
    super.dispose();
  }
}
