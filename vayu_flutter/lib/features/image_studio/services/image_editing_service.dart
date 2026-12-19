import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import '../providers/image_provider_adapter.dart';
import '../providers/model_router.dart';

class ImageEditingService {
  final ImageProviderInterface provider;
  final ModelRouter router;

  const ImageEditingService({
    required this.provider,
    required this.router,
  });

  Future<ImageOperationResult> edit(ImageEditRequest request) async {
    final isBackground = request.mode.apiValue.startsWith('bg_');
    final decision = router.resolve(
      operation: isBackground
          ? ImageOperationType.background
          : ImageOperationType.edit,
      requestedModelId: request.modelId,
      requiresMask: (request.maskBase64 ?? '').isNotEmpty,
      requiresRemoveBackground: request.mode == ImageEditMode.bgRemove,
    );

    if (!decision.isSupported) {
      throw ImageStudioApiException(
        code: 'unsupported_or_unconfigured',
        message: decision.reason,
      );
    }

    return provider.edit(request);
  }
}
