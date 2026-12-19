import { handleOptions, errorResponse, jsonResponse } from '../_shared/cors.ts';
import { requireAuthenticatedUser } from '../_shared/auth.ts';
import {
  ALLOWED_ASPECT_RATIOS,
  MAX_PROMPT_LENGTH,
  checkUserBurstLimit,
} from '../_shared/rateLimit.ts';
import {
  type GeneratedOutputBinary,
  ProviderApiError,
  resolveModelForTask,
  runAiHordeImage,
  runCloudflareImage,
  runGeminiImage,
  runHuggingFaceImage,
  runOpenAiGenerate,
  runPollinationsImage,
  runStabilityGenerate,
} from '../_shared/providers.ts';

Deno.serve(async (req: Request) => {
  const preflight = handleOptions(req);
  if (preflight) return preflight;

  const { auth, response } = await requireAuthenticatedUser(req);
  if (response || !auth) return response!;

  const { user, supabase } = auth;

  try {
    const body = await req.json();
    const rawPrompt = typeof body.prompt === 'string' ? body.prompt.trim() : '';
    const negativePrompt =
      typeof body.negative_prompt === 'string' ? body.negative_prompt.trim() : '';
    const requestedModel =
      typeof body.model === 'string' ? body.model.trim() : 'auto';
    const aspectRatio =
      typeof body.aspect_ratio === 'string' &&
      (ALLOWED_ASPECT_RATIOS as readonly string[]).includes(body.aspect_ratio)
        ? body.aspect_ratio
        : '1:1';
    const quality = typeof body.quality === 'string' ? body.quality : 'standard';
    const stylePreset =
      typeof body.style_preset === 'string' ? body.style_preset.trim() : '';
    const requestedOutputs = Math.min(Math.max(Number(body.n ?? 1) || 1, 1), 4);

    if (!rawPrompt) {
      return errorResponse('invalid_input', 'Prompt is required.', 400);
    }
    if (rawPrompt.length > MAX_PROMPT_LENGTH) {
      return errorResponse(
        'invalid_input',
        `Prompt exceeds ${MAX_PROMPT_LENGTH} characters.`,
        400,
      );
    }

    const burst = await checkUserBurstLimit(supabase, user.id);
    if (!burst.allowed) {
      return errorResponse(
        'rate_limited',
        'Too many image requests in one minute. Please wait briefly.',
        429,
      );
    }

    let model = resolveModelForTask({
      operation: 'generate',
      requestedModelId: requestedModel,
      quality,
      requestedOutputs,
    });

    const styledPrompt = stylePreset
      ? `${rawPrompt}, ${stylePreset} style, refined composition, crisp lighting`
      : rawPrompt;

    const generationId = crypto.randomUUID();
    const { error: insertError } = await supabase.from('image_generations').insert({
      id: generationId,
      user_id: user.id,
      prompt: rawPrompt,
      negative_prompt: negativePrompt || null,
      model: model.id,
      provider: model.provider,
      operation_type: 'generate',
      image_path: '',
      status: 'processing',
      aspect_ratio: aspectRatio,
    });

    if (insertError) {
      return errorResponse('db_error', insertError.message, 500);
    }

    async function invokeForModel(targetModel: typeof model): Promise<GeneratedOutputBinary[]> {
      switch (targetModel.provider) {
        case 'cloudflare':
          return await runCloudflareImage({
            modelId: targetModel.id,
            prompt: styledPrompt,
            negativePrompt,
            aspectRatio,
          });
        case 'huggingface':
          return await runHuggingFaceImage({ prompt: styledPrompt });
        case 'pollinations':
          return await runPollinationsImage({ prompt: styledPrompt, aspectRatio });
        case 'aihorde':
          return await runAiHordeImage({
            prompt: styledPrompt,
            negativePrompt,
            aspectRatio,
            n: requestedOutputs,
          });
        case 'gemini':
          return await runGeminiImage({
            modelId: targetModel.id,
            prompt: styledPrompt,
            aspectRatio,
            quality,
          });
        case 'stability':
          return await runStabilityGenerate({
            prompt: rawPrompt,
            negativePrompt,
            aspectRatio,
            stylePreset,
          });
        case 'openai':
          return await runOpenAiGenerate({
            modelId: targetModel.id,
            prompt: styledPrompt,
            aspectRatio,
            quality,
            n: Math.min(requestedOutputs, targetModel.maxOutputs),
          });
      }
    }

    try {
      let binaries: GeneratedOutputBinary[];
      try {
        binaries = await invokeForModel(model);
      } catch (err) {
        // If auto-routed billed Gemini/OpenAI hits billing/429, fall back cleanly to free AI Horde
        if (
          requestedModel === 'auto' &&
          model.provider !== 'aihorde' &&
          err instanceof ProviderApiError &&
          (err.status === 402 || err.status === 429)
        ) {
          model = resolveModelForTask({
            operation: 'generate',
            requestedModelId: 'aihorde-community',
            aspectRatio,
          });
          binaries = await invokeForModel(model);
        } else {
          throw err;
        }
      }

      const uploadedItems: Array<{
        id: string;
        output_path: string;
        signed_url: string;
        model: string;
        provider: string;
      }> = [];

      for (let i = 0; i < binaries.length; i++) {
        const bin = binaries[i];
        const rowId = i === 0 ? generationId : crypto.randomUUID();
        const ext = bin.mimeType.includes('webp')
          ? 'webp'
          : bin.mimeType.includes('jpeg')
          ? 'jpg'
          : 'png';
        const outputPath = `${user.id}/outputs/${rowId}.${ext}`;

        const { error: uploadError } = await supabase.storage
          .from('ai-images')
          .upload(outputPath, bin.bytes, {
            contentType: bin.mimeType,
            upsert: true,
          });
        if (uploadError) {
          throw new ProviderApiError('storage_error', uploadError.message, 500);
        }

        if (i === 0) {
          await supabase
            .from('image_generations')
            .update({
              model: model.id,
              provider: model.provider,
              output_path: outputPath,
              status: 'completed',
              error_message: null,
            })
            .eq('id', rowId)
            .eq('user_id', user.id);
        } else {
          await supabase.from('image_generations').insert({
            id: rowId,
            user_id: user.id,
            prompt: rawPrompt,
            negative_prompt: negativePrompt || null,
            model: model.id,
            provider: model.provider,
            operation_type: 'generate',
            image_path: '',
            output_path: outputPath,
            status: 'completed',
            aspect_ratio: aspectRatio,
          });
        }

        const { data: signed } = await supabase.storage
          .from('ai-images')
          .createSignedUrl(outputPath, 3600);

        uploadedItems.push({
          id: rowId,
          output_path: outputPath,
          signed_url: signed?.signedUrl ?? '',
          model: model.id,
          provider: model.provider,
        });
      }

      return jsonResponse({
        generation: uploadedItems[0],
        outputs: uploadedItems,
      });
    } catch (providerErr) {
      const message =
        providerErr instanceof Error ? providerErr.message : 'Generation failed.';
      const status =
        providerErr instanceof ProviderApiError ? providerErr.status : 500;
      const code =
        providerErr instanceof ProviderApiError ? providerErr.code : 'generation_failed';

      await supabase
        .from('image_generations')
        .update({
          status: 'failed',
          error_message: message,
        })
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
