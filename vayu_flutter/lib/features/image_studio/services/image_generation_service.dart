import '../models/image_model_info.dart';
import '../models/image_requests.dart';
import '../providers/image_provider_adapter.dart';
import '../providers/model_router.dart';

class ImageGenerationService {
  final ImageProviderInterface provider;
  final ModelRouter router;

  const ImageGenerationService({
    required this.provider,
    required this.router,
  });

  Future<ImageOperationResult> generate(ImageGenerateRequest request) async {
    final decision = router.resolve(
      operation: ImageOperationType.generate,
      requestedModelId: request.modelId,
      aspectRatio: request.aspectRatio,
      quality: request.quality,
      requestedOutputs: request.outputCount,
    );

    if (!decision.isSupported) {
      throw ImageStudioApiException(
        code: 'unsupported_or_unconfigured',
        message: decision.reason,
      );
    }

    return provider.generate(request);
  }
}
