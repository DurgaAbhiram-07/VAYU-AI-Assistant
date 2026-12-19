import '../models/image_model_info.dart';
import 'model_registry.dart';

class ModelRouteDecision {
  final ImageModelInfo? model;
  final bool isSupported;
  final String reason;

  const ModelRouteDecision({
    required this.model,
    required this.isSupported,
    required this.reason,
  });
}

/// Automatically selects the optimal model based on operation, capabilities,
/// aspect ratio, quality, and configured providers—or validates manual selection.
class ModelRouter {
  final ModelRegistry registry;

  const ModelRouter(this.registry);

  ModelRouteDecision resolve({
    required ImageOperationType operation,
    String requestedModelId = 'auto',
    String aspectRatio = '1:1',
    String quality = 'standard',
    bool requiresMask = false,
    bool requiresRemoveBackground = false,
    bool requiresUpscale = false,
    int requestedOutputs = 1,
  }) {
    final available = registry.availableModelsFor(operation);

    if (requestedModelId != 'auto') {
      final manual = registry.findById(requestedModelId);
      if (manual == null || !manual.supportsOperation(operation)) {
        return const ModelRouteDecision(
          model: null,
          isSupported: false,
          reason: 'Selected model does not support this operation.',
        );
      }
      if (!manual.available) {
        return ModelRouteDecision(
          model: manual,
          isSupported: false,
          reason:
              '${manual.displayName} requires ${manual.provider.label} credentials configured on Supabase.',
        );
      }
      if (requiresUpscale && !manual.supportsUpscale) {
        return ModelRouteDecision(
          model: manual,
          isSupported: false,
          reason:
              '${manual.displayName} cannot upscale pixel resolution. Choose Stability 4K Upscale or switch to Detail/Lighting/Color boost.',
        );
      }
      if (requiresRemoveBackground && !manual.supportsRemoveBackground) {
        return ModelRouteDecision(
          model: manual,
          isSupported: false,
          reason:
              '${manual.displayName} does not support transparent background removal.',
        );
      }
      if (!manual.supportedAspectRatios.contains(aspectRatio)) {
        return ModelRouteDecision(
          model: manual,
          isSupported: false,
          reason: '${manual.displayName} does not support aspect ratio $aspectRatio.',
        );
      }
      return ModelRouteDecision(
        model: manual,
        isSupported: true,
        reason: 'Manual selection: ${manual.displayName}',
      );
    }

    if (available.isEmpty) {
      return ModelRouteDecision(
        model: null,
        isSupported: false,
        reason:
            'No live provider configured for ${operation.label}. Deploy Edge Functions and set GEMINI_API_KEY, STABILITY_API_KEY, or OPENAI_API_KEY.',
      );
    }

    final ratioFiltered = available
        .where((m) => m.supportedAspectRatios.contains(aspectRatio))
        .toList();
    final pool = ratioFiltered.isNotEmpty ? ratioFiltered : available;

    const preferredOrder = [
      'cf-flux-1-schnell',
      'hf-flux-1-schnell',
      'pollinations-flux',
      'cf-sdxl-base',
      'cf-sd-img2img',
      'stability-sd35-core',
      'stability-edit-suite',
      'stability-upscale-conservative',
      'gpt-image-2.5-sunburst',
      'gemini-3.1-flash-image',
      'gemini-2.5-flash-image',
      'gemini-3-pro-image',
      'aihorde-community',
    ];

    ImageModelInfo pickByPriority(List<ImageModelInfo> list) {
      for (final id in preferredOrder) {
        final found = list.where((m) => m.id == id);
        if (found.isNotEmpty) return found.first;
      }
      return list.first;
    }

    if (requiresUpscale) {
      final upscaler = pool.where((m) => m.supportsUpscale).toList();
      if (upscaler.isEmpty) {
        return const ModelRouteDecision(
          model: null,
          isSupported: false,
          reason:
              'Upscaling requires Stability AI or AI Horde Free.',
        );
      }
      final picked = pickByPriority(upscaler);
      return ModelRouteDecision(
        model: picked,
        isSupported: true,
        reason: 'Auto-routed to ${picked.displayName}.',
      );
    }

    if (requiresRemoveBackground) {
      final bg = pool.where((m) => m.supportsRemoveBackground).toList();
      if (bg.isEmpty) {
        return const ModelRouteDecision(
          model: null,
          isSupported: false,
          reason:
              'Background removal requires Stability AI, OpenAI, or AI Horde Free.',
        );
      }
      final picked = pickByPriority(bg);
      return ModelRouteDecision(
        model: picked,
        isSupported: true,
        reason: 'Auto-routed to ${picked.displayName}.',
      );
    }

    if (requiresMask) {
      final masked = pool.where((m) => m.supportsMaskInpainting).toList();
      if (masked.isNotEmpty) {
        final picked = pickByPriority(masked);
        return ModelRouteDecision(
          model: picked,
          isSupported: true,
          reason: 'Auto-routed to ${picked.displayName} for mask editing.',
        );
      }
    }

    if (requestedOutputs > 1) {
      final multi = pool.where((m) => m.maxOutputs >= requestedOutputs).toList();
      if (multi.isNotEmpty) {
        final picked = pickByPriority(multi);
        return ModelRouteDecision(
          model: picked,
          isSupported: true,
          reason: 'Auto-routed to ${picked.displayName} for multi-output generation.',
        );
      }
    }

    if (quality == 'high') {
      final pro = pool.where((m) => m.tier == 'pro').toList();
      if (pro.isNotEmpty) {
        return ModelRouteDecision(
          model: pro.first,
          isSupported: true,
          reason: 'Auto-routed to ${pro.first.displayName} for high quality.',
        );
      }
    }

    final best = pickByPriority(pool);
    return ModelRouteDecision(
      model: best,
      isSupported: true,
      reason: 'Auto-routed to ${best.displayName}.',
    );
  }
}
