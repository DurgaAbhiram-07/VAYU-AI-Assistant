import '../models/image_model_info.dart';

class ModelRegistry {
  /// Default catalog supporting 100% free zero-billing generation via AI Horde
  /// immediately out of the box, plus fast no-card free backend providers
  /// (Cloudflare Workers AI, Hugging Face, Pollinations) and optional paid tiers.
  static const List<ImageModelInfo> defaultUnconfiguredCatalog = [
    ImageModelInfo(
      id: 'aihorde-community',
      provider: ImageProviderKind.aihorde,
      displayName: 'AI Horde Free (No Billing)',
      description:
          '100% free no-billing community GPU network for Create, Edit, Upscale & Cutout.',
      operations: [
        ImageOperationType.generate,
        ImageOperationType.edit,
        ImageOperationType.enhance,
        ImageOperationType.background,
      ],
      supportsNegativePrompt: true,
      supportsMaskInpainting: true,
      supportsRemoveBackground: true,
      supportsUpscale: true,
      maxOutputs: 2,
      tier: 'free',
      available: true,
    ),
    ImageModelInfo(
      id: 'cf-flux-1-schnell',
      provider: ImageProviderKind.cloudflare,
      displayName: 'Cloudflare FLUX.1 Schnell (Free)',
      description: 'Fast ~3s generation via Cloudflare Workers AI (10,000 free neurons/day, no card).',
      operations: [ImageOperationType.generate],
      tier: 'free',
      available: false,
    ),
    ImageModelInfo(
      id: 'cf-sdxl-base',
      provider: ImageProviderKind.cloudflare,
      displayName: 'Cloudflare SDXL Base (Free)',
      description: 'Free SDXL generation with negative prompts (10,000 free neurons/day).',
      operations: [ImageOperationType.generate],
      supportsNegativePrompt: true,
      tier: 'free',
      available: false,
    ),
    ImageModelInfo(
      id: 'cf-sd-img2img',
      provider: ImageProviderKind.cloudflare,
      displayName: 'Cloudflare SD Edit & Enhance (Free)',
      description: 'Free image-to-image editing and detail enhancement.',
      operations: [
        ImageOperationType.edit,
        ImageOperationType.enhance,
        ImageOperationType.background,
      ],
      supportsNegativePrompt: true,
      supportsMaskInpainting: true,
      tier: 'free',
      available: false,
    ),
    ImageModelInfo(
      id: 'hf-flux-1-schnell',
      provider: ImageProviderKind.huggingface,
      displayName: 'Hugging Face FLUX.1 (Free)',
      description: 'Fast FLUX generation with a free Hugging Face account token.',
      operations: [ImageOperationType.generate],
      tier: 'free',
      available: false,
    ),
    ImageModelInfo(
      id: 'pollinations-flux',
      provider: ImageProviderKind.pollinations,
      displayName: 'Pollinations FLUX (Free Key)',
      description: 'Free FLUX generation & background edits using a free Pollinations key.',
      operations: [
        ImageOperationType.generate,
        ImageOperationType.edit,
        ImageOperationType.background,
      ],
      tier: 'free',
      available: false,
    ),
    ImageModelInfo(
      id: 'gemini-2.5-flash-image',
      provider: ImageProviderKind.gemini,
      displayName: 'Gemini 2.5 Flash Image',
      description: 'Requires billed Gemini tier.',
      operations: [
        ImageOperationType.generate,
        ImageOperationType.edit,
        ImageOperationType.enhance,
        ImageOperationType.background,
      ],
      tier: 'fast',
      available: false,
    ),
    ImageModelInfo(
      id: 'gemini-3.1-flash-image',
      provider: ImageProviderKind.gemini,
      displayName: 'Gemini 3.1 Flash Image',
      description: 'Requires billed Gemini tier.',
      operations: [
        ImageOperationType.generate,
        ImageOperationType.edit,
        ImageOperationType.enhance,
        ImageOperationType.background,
      ],
      supportsQualityOptions: true,
      tier: 'balanced',
      available: false,
    ),
    ImageModelInfo(
      id: 'gemini-3-pro-image',
      provider: ImageProviderKind.gemini,
      displayName: 'Gemini 3 Pro Image',
      description: 'Requires billed Gemini tier.',
      operations: [
        ImageOperationType.generate,
        ImageOperationType.edit,
        ImageOperationType.enhance,
        ImageOperationType.background,
      ],
      supportsQualityOptions: true,
      tier: 'pro',
      available: false,
    ),
    ImageModelInfo(
      id: 'stability-sd35-core',
      provider: ImageProviderKind.stability,
      displayName: 'Stable Image Core',
      description: 'Requires STABILITY_API_KEY.',
      operations: [ImageOperationType.generate],
      supportsNegativePrompt: true,
      tier: 'balanced',
      available: false,
    ),
    ImageModelInfo(
      id: 'stability-edit-suite',
      provider: ImageProviderKind.stability,
      displayName: 'Stability Edit & Cutout',
      description: 'Requires STABILITY_API_KEY.',
      operations: [ImageOperationType.edit, ImageOperationType.background],
      supportsNegativePrompt: true,
      supportsMaskInpainting: true,
      supportsRemoveBackground: true,
      tier: 'specialized',
      available: false,
    ),
    ImageModelInfo(
      id: 'stability-upscale-conservative',
      provider: ImageProviderKind.stability,
      displayName: 'Stability 4K Upscale',
      description: 'Requires STABILITY_API_KEY.',
      operations: [ImageOperationType.enhance],
      supportsNegativePrompt: true,
      supportsUpscale: true,
      tier: 'specialized',
      available: false,
    ),
    ImageModelInfo(
      id: 'gpt-image-2.5-sunburst',
      provider: ImageProviderKind.openai,
      displayName: 'GPT Image 2.5 Sunburst',
      description: 'Requires OPENAI_API_KEY.',
      operations: [
        ImageOperationType.generate,
        ImageOperationType.edit,
        ImageOperationType.background,
      ],
      supportsMaskInpainting: true,
      supportsRemoveBackground: true,
      supportsQualityOptions: true,
      maxOutputs: 4,
      tier: 'pro',
      available: false,
    ),
  ];

  List<ImageModelInfo> _models =
      List<ImageModelInfo>.from(defaultUnconfiguredCatalog);
  Map<String, bool> _providerAvailability = const {'aihorde': true};

  List<ImageModelInfo> get allModels => List.unmodifiable(_models);

  List<ImageModelInfo> modelsFor(ImageOperationType op) {
    return _models.where((m) => m.supportsOperation(op)).toList();
  }

  List<ImageModelInfo> availableModelsFor(ImageOperationType op) {
    return _models.where((m) => m.available && m.supportsOperation(op)).toList();
  }

  bool get hasAnyConfiguredModel => _models.any((m) => m.available);

  Map<String, bool> get providerAvailability =>
      Map.unmodifiable(_providerAvailability);

  ImageModelInfo? findById(String id) {
    for (final m in _models) {
      if (m.id == id) return m;
    }
    return null;
  }

  void updateFromBackend(
    List<ImageModelInfo> models,
    Map<String, bool> providers,
  ) {
    if (models.isNotEmpty) {
      _models = models;
    }
    _providerAvailability = providers;
  }
}
