enum ImageOperationType {
  generate('generate', 'Create'),
  edit('edit', 'Edit'),
  enhance('enhance', 'Enhance'),
  background('background', 'Background');

  final String apiValue;
  final String label;
  const ImageOperationType(this.apiValue, this.label);

  static ImageOperationType fromApi(String? raw) {
    return ImageOperationType.values.firstWhere(
      (e) => e.apiValue == raw,
      orElse: () => ImageOperationType.generate,
    );
  }
}

enum ImageProviderKind {
  cloudflare('cloudflare', 'Cloudflare Free'),
  huggingface('huggingface', 'Hugging Face Free'),
  pollinations('pollinations', 'Pollinations Free'),
  aihorde('aihorde', 'AI Horde Free'),
  gemini('gemini', 'Google Gemini'),
  stability('stability', 'Stability AI'),
  openai('openai', 'OpenAI');

  final String apiValue;
  final String label;
  const ImageProviderKind(this.apiValue, this.label);

  static ImageProviderKind fromApi(String? raw) {
    return ImageProviderKind.values.firstWhere(
      (e) => e.apiValue == raw,
      orElse: () => ImageProviderKind.aihorde,
    );
  }
}

class ImageModelInfo {
  final String id;
  final ImageProviderKind provider;
  final String displayName;
  final String description;
  final List<ImageOperationType> operations;
  final bool supportsNegativePrompt;
  final bool supportsMaskInpainting;
  final bool supportsRemoveBackground;
  final bool supportsUpscale;
  final bool supportsQualityOptions;
  final int maxOutputs;
  final List<String> supportedAspectRatios;
  final String tier;
  final bool available;

  const ImageModelInfo({
    required this.id,
    required this.provider,
    required this.displayName,
    required this.description,
    required this.operations,
    this.supportsNegativePrompt = false,
    this.supportsMaskInpainting = false,
    this.supportsRemoveBackground = false,
    this.supportsUpscale = false,
    this.supportsQualityOptions = false,
    this.maxOutputs = 1,
    this.supportedAspectRatios = const ['1:1', '3:4', '4:3', '9:16', '16:9'],
    this.tier = 'balanced',
    this.available = false,
  });

  bool supportsOperation(ImageOperationType op) => operations.contains(op);

  factory ImageModelInfo.fromJson(Map<String, dynamic> json) {
    final opsRaw = (json['operations'] as List<dynamic>? ?? [])
        .map((e) => ImageOperationType.fromApi(e.toString()))
        .toList();
    final ratiosRaw = (json['supportedAspectRatios'] as List<dynamic>? ??
            const ['1:1', '3:4', '4:3', '9:16', '16:9'])
        .map((e) => e.toString())
        .toList();

    return ImageModelInfo(
      id: (json['id'] ?? '').toString(),
      provider: ImageProviderKind.fromApi(json['provider']?.toString()),
      displayName: (json['displayName'] ?? json['id'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      operations: opsRaw,
      supportsNegativePrompt: json['supportsNegativePrompt'] == true,
      supportsMaskInpainting: json['supportsMaskInpainting'] == true,
      supportsRemoveBackground: json['supportsRemoveBackground'] == true,
      supportsUpscale: json['supportsUpscale'] == true,
      supportsQualityOptions: json['supportsQualityOptions'] == true,
      maxOutputs: (json['maxOutputs'] as num?)?.toInt() ?? 1,
      supportedAspectRatios: ratiosRaw,
      tier: (json['tier'] ?? 'balanced').toString(),
      available: json['available'] == true,
    );
  }
}

class AspectRatioOption {
  final String value;
  final String label;
  final double ratio;

  const AspectRatioOption(this.value, this.label, this.ratio);

  static const List<AspectRatioOption> defaults = [
    AspectRatioOption('1:1', '1:1 Square', 1.0),
    AspectRatioOption('3:4', '3:4 Portrait', 3 / 4),
    AspectRatioOption('4:3', '4:3 Classic', 4 / 3),
    AspectRatioOption('9:16', '9:16 Story', 9 / 16),
    AspectRatioOption('16:9', '16:9 Wide', 16 / 9),
  ];
}

class StylePresetOption {
  final String name;
  const StylePresetOption(this.name);

  static const List<String> all = [
    'Photorealistic',
    'Cinematic',
    'DSLR',
    'Portrait',
    'Landscape',
    'Product Photography',
    'Anime',
    '3D',
    'Digital Art',
    'Minimalist',
  ];
}
