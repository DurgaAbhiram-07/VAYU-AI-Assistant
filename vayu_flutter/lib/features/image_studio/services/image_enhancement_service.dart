import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import '../providers/image_provider_adapter.dart';
import '../providers/model_router.dart';

class ImageEnhancementService {
  final ImageProviderInterface provider;
  final ModelRouter router;

  const ImageEnhancementService({
    required this.provider,
    required this.router,
  });

  Future<ImageOperationResult> enhance(ImageEnhanceRequest request) async {
    final decision = router.resolve(
      operation: ImageOperationType.enhance,
      requestedModelId: request.modelId,
      requiresUpscale: request.mode.requiresUpscale,
    );

    if (!decision.isSupported) {
      throw ImageStudioApiException(
        code: 'unsupported_or_unconfigured',
        message: decision.reason,
      );
    }

    return provider.enhance(request);
  }
}
