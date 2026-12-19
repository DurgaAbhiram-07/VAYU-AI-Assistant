class ImageGenerateRequest {
  final String prompt;
  final String negativePrompt;
  final String modelId; // 'auto' or explicit model ID
  final String aspectRatio;
  final String quality; // 'standard' | 'high'
  final String stylePreset;
  final int outputCount;

  const ImageGenerateRequest({
    required this.prompt,
    this.negativePrompt = '',
    this.modelId = 'auto',
    this.aspectRatio = '1:1',
    this.quality = 'standard',
    this.stylePreset = 'Photorealistic',
    this.outputCount = 1,
  });

  Map<String, dynamic> toPayload() => {
        'prompt': prompt,
        if (negativePrompt.trim().isNotEmpty)
          'negative_prompt': negativePrompt.trim(),
        'model': modelId,
        'aspect_ratio': aspectRatio,
        'quality': quality,
        if (stylePreset.trim().isNotEmpty) 'style_preset': stylePreset.trim(),
        'n': outputCount,
      };
}

enum ImageEditMode {
  generalEdit('general_edit', 'Custom Edit'),
  inpaint('inpaint', 'Mask Inpaint'),
  objectRemove('object_remove', 'Remove Object'),
  lightingColor('lighting_color', 'Lighting & Color'),
  portraitRetouch('portrait_retouch', 'Portrait'),
  transform('transform', 'Transform'),
  bgBlur('bg_blur', 'Background Blur'),
  bgReplace('bg_replace', 'Replace Background'),
  bgRemove('bg_remove', 'Remove Background');

  final String apiValue;
  final String label;
  const ImageEditMode(this.apiValue, this.label);
}

class ImageEditRequest {
  final String imagePath;
  final String prompt;
  final String negativePrompt;
  final String modelId;
  final ImageEditMode mode;
  final String? maskBase64;
  final String? backgroundImagePath;

  const ImageEditRequest({
    required this.imagePath,
    required this.prompt,
    this.negativePrompt = '',
    this.modelId = 'auto',
    this.mode = ImageEditMode.generalEdit,
    this.maskBase64,
    this.backgroundImagePath,
  });

  Map<String, dynamic> toPayload() => {
        'image_path': imagePath,
        'prompt': prompt,
        if (negativePrompt.trim().isNotEmpty)
          'negative_prompt': negativePrompt.trim(),
        'model': modelId,
        'edit_mode': mode.apiValue,
        if (maskBase64 != null && maskBase64!.isNotEmpty)
          'mask_base64': maskBase64,
        if (backgroundImagePath != null && backgroundImagePath!.isNotEmpty)
          'background_image_path': backgroundImagePath,
      };
}

enum ImageEnhanceMode {
  detail('detail', 'Detail Boost', requiresUpscale: false),
  sharpen('sharpen', 'Sharpness', requiresUpscale: false),
  denoise('denoise', 'Noise Reduction', requiresUpscale: false),
  lighting('lighting', 'Lighting Fix', requiresUpscale: false),
  color('color', 'Color Correction', requiresUpscale: false),
  resolution('resolution', 'Resolution+', requiresUpscale: true),
  upscale('upscale', '4K Upscale', requiresUpscale: true);

  final String apiValue;
  final String label;
  final bool requiresUpscale;
  const ImageEnhanceMode(
    this.apiValue,
    this.label, {
    required this.requiresUpscale,
  });
}

class ImageEnhanceRequest {
  final String imagePath;
  final ImageEnhanceMode mode;
  final String prompt;
  final String modelId;

  const ImageEnhanceRequest({
    required this.imagePath,
    required this.mode,
    this.prompt = '',
    this.modelId = 'auto',
  });

  Map<String, dynamic> toPayload() => {
        'image_path': imagePath,
        'enhance_mode': mode.apiValue,
        if (prompt.trim().isNotEmpty) 'prompt': prompt.trim(),
        'model': modelId,
      };
}
