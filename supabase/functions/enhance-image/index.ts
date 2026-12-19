import { handleOptions, errorResponse, jsonResponse } from '../_shared/cors.ts';
import { requireAuthenticatedUser } from '../_shared/auth.ts';
import {
  MAX_UPLOAD_BYTES,
  assertOwnedStoragePath,
  checkUserBurstLimit,
} from '../_shared/rateLimit.ts';
import {
  type GeneratedOutputBinary,
  IDENTITY_PRESERVATION_GUARDRAIL,
  ProviderApiError,
  resolveModelForTask,
  runAiHordeImage,
  runCloudflareImage,
  runGeminiImage,
  runStabilityEditOrEnhance,
} from '../_shared/providers.ts';

const ENHANCE_INSTRUCTIONS: Record<string, string> = {
  upscale: 'High-resolution fidelity upscale preserving original details cleanly.',
  resolution: 'Increase fine texture clarity and perceived photographic crispness without distorting subjects.',
  denoise: 'Reduce digital grain and compression noise gently while keeping edges crisp and natural.',
  sharpen: 'Improve micro-contrast and natural optical sharpness without halos or oversharpening artifacts.',
  lighting: 'Balance exposure, dynamic range, shadows, and highlights naturally while keeping identity unchanged.',
  color: 'Perform balanced, realistic color correction and natural white balance refinement.',
  detail: 'Restore subtle fine textures and surface clarity cleanly without changing facial structure.',
};

Deno.serve(async (req: Request) => {
  const preflight = handleOptions(req);
  if (preflight) return preflight;

  const { auth, response } = await requireAuthenticatedUser(req);
  if (response || !auth) return response!;

  const { user, supabase } = auth;

  try {
    const body = await req.json();
    const imagePath = typeof body.image_path === 'string' ? body.image_path.trim() : '';
    const enhanceMode =
      typeof body.enhance_mode === 'string' ? body.enhance_mode.trim() : 'detail';
    const customNote = typeof body.prompt === 'string' ? body.prompt.trim() : '';
    const requestedModel =
      typeof body.model === 'string' ? body.model.trim() : 'auto';

    if (!assertOwnedStoragePath(user.id, imagePath)) {
      return errorResponse('forbidden', 'Invalid or unauthorized image path.', 403);
    }

    const burst = await checkUserBurstLimit(supabase, user.id);
    if (!burst.allowed) {
      return errorResponse(
        'rate_limited',
        'Too many image requests in one minute. Please wait briefly.',
        429,
      );
    }

    const needsUpscale = enhanceMode === 'upscale' || enhanceMode === 'resolution';
    let model = resolveModelForTask({
      operation: 'enhance',
      requestedModelId: requestedModel,
      needsUpscale,
    });

    const { data: sourceBlob, error: downloadError } = await supabase.storage
      .from('ai-images')
      .download(imagePath);
    if (downloadError || !sourceBlob) {
      return errorResponse(
        'not_found',
        'Source image could not be loaded from private storage.',
        404,
      );
    }

    const sourceBytes = new Uint8Array(await sourceBlob.arrayBuffer());
    if (sourceBytes.byteLength > MAX_UPLOAD_BYTES) {
      return errorResponse('invalid_input', 'Source image exceeds size limit.', 413);
    }

    const baseInstruction = ENHANCE_INSTRUCTIONS[enhanceMode] ?? ENHANCE_INSTRUCTIONS.detail;
    const promptText = customNote ? `${baseInstruction} ${customNote}` : baseInstruction;
    const generationId = crypto.randomUUID();

    await supabase.from('image_generations').insert({
      id: generationId,
      user_id: user.id,
      prompt: `AI Enhance (${enhanceMode}): ${promptText}`,
      model: model.id,
      provider: model.provider,
      operation_type: 'enhance',
      image_path: imagePath,
      status: 'processing',
    });

    async function invokeForModel(targetModel: typeof model): Promise<GeneratedOutputBinary[]> {
      if (targetModel.provider === 'cloudflare') {
        return await runCloudflareImage({
          modelId: targetModel.id,
          prompt: promptText,
          sourceBytes,
        });
      }
      if (targetModel.provider === 'aihorde') {
        return await runAiHordeImage({
          prompt: promptText,
          sourceBytes,
          postProcessing: needsUpscale ? ['RealESRGAN_x4plus'] : ['GFPGAN'],
        });
      }
      if (targetModel.provider === 'stability') {
        return await runStabilityEditOrEnhance({
          mode: 'upscale',
          sourceBytes,
          prompt: promptText,
        });
      }
      return await runGeminiImage({
        modelId: targetModel.id,
        prompt: `${IDENTITY_PRESERVATION_GUARDRAIL}\n\n${promptText}`,
        sourceBytes,
        sourceMime: sourceBlob.type || 'image/jpeg',
      });
    }

    try {
      let binaries: GeneratedOutputBinary[];
      try {
        binaries = await invokeForModel(model);
      } catch (err) {
        if (
          requestedModel === 'auto' &&
          model.provider !== 'aihorde' &&
          err instanceof ProviderApiError &&
          (err.status === 402 || err.status === 429)
        ) {
          model = resolveModelForTask({
            operation: 'enhance',
            requestedModelId: 'aihorde-community',
          });
          binaries = await invokeForModel(model);
        } else {
          throw err;
        }
      }

      const outBin = binaries[0];
      const ext = outBin.mimeType.includes('webp') ? 'webp' : 'png';
      const outputPath = `${user.id}/outputs/${generationId}.${ext}`;
      const { error: uploadError } = await supabase.storage
        .from('ai-images')
        .upload(outputPath, outBin.bytes, {
          contentType: outBin.mimeType,
          upsert: true,
        });
      if (uploadError) {
        throw new ProviderApiError('storage_error', uploadError.message, 500);
      }

      await supabase
        .from('image_generations')
        .update({
          model: model.id,
          provider: model.provider,
          output_path: outputPath,
          status: 'completed',
          error_message: null,
        })
        .eq('id', generationId)
        .eq('user_id', user.id);

      const { data: signedOut } = await supabase.storage
        .from('ai-images')
        .createSignedUrl(outputPath, 3600);
      const { data: signedSrc } = await supabase.storage
        .from('ai-images')
        .createSignedUrl(imagePath, 3600);

      return jsonResponse({
        generation: {
          id: generationId,
          image_path: imagePath,
          output_path: outputPath,
          signed_url: signedOut?.signedUrl ?? '',
          signed_source_url: signedSrc?.signedUrl ?? '',
          model: model.id,
          provider: model.provider,
          operation_type: 'enhance',
        },
      });
    } catch (providerErr) {
      const message =
        providerErr instanceof Error ? providerErr.message : 'Enhancement failed.';
      const status =
        providerErr instanceof ProviderApiError ? providerErr.status : 500;
      const code =
        providerErr instanceof ProviderApiError ? providerErr.code : 'enhance_failed';

      await supabase
        .from('image_generations')
        .update({ status: 'failed', error_message: message })
        .eq('id', generationId)
        .eq('user_id', user.id);

      return errorResponse(code, message, status, { generation_id: generationId });
    }
  } catch (err) {
    if (err instanceof ProviderApiError) {
      return errorResponse(err.code, err.message, err.status);
    }
    return errorResponse('bad_request', String(err), 400);
  }
});
