import { handleOptions, errorResponse, jsonResponse } from '../_shared/cors.ts';
import { requireAuthenticatedUser } from '../_shared/auth.ts';
import {
  MAX_PROMPT_LENGTH,
  MAX_UPLOAD_BYTES,
  assertOwnedStoragePath,
  checkUserBurstLimit,
  decodeBase64Bytes,
} from '../_shared/rateLimit.ts';
import {
  type GeneratedOutputBinary,
  IDENTITY_PRESERVATION_GUARDRAIL,
  ProviderApiError,
  resolveModelForTask,
  runAiHordeImage,
  runCloudflareImage,
  runGeminiImage,
  runOpenAiEdit,
  runStabilityEditOrEnhance,
} from '../_shared/providers.ts';

Deno.serve(async (req: Request) => {
  const preflight = handleOptions(req);
  if (preflight) return preflight;

  const { auth, response } = await requireAuthenticatedUser(req);
  if (response || !auth) return response!;

  const { user, supabase } = auth;

  try {
    const body = await req.json();
    const imagePath = typeof body.image_path === 'string' ? body.image_path.trim() : '';
    const bgImagePath =
      typeof body.background_image_path === 'string'
        ? body.background_image_path.trim()
        : '';
    const maskBase64 =
      typeof body.mask_base64 === 'string' ? body.mask_base64.trim() : '';
    const rawPrompt = typeof body.prompt === 'string' ? body.prompt.trim() : '';
    const negativePrompt =
      typeof body.negative_prompt === 'string' ? body.negative_prompt.trim() : '';
    const editMode =
      typeof body.edit_mode === 'string' ? body.edit_mode.trim() : 'general_edit';
    const requestedModel =
      typeof body.model === 'string' ? body.model.trim() : 'auto';
    const operationType =
      editMode.startsWith('bg_') ? 'background' : 'edit';

    if (!assertOwnedStoragePath(user.id, imagePath)) {
      return errorResponse('forbidden', 'Invalid or unauthorized image path.', 403);
    }
    if (bgImagePath && !assertOwnedStoragePath(user.id, bgImagePath)) {
      return errorResponse('forbidden', 'Invalid background image path.', 403);
    }
    if (!rawPrompt && editMode !== 'bg_remove') {
      return errorResponse('invalid_input', 'Editing instruction is required.', 400);
    }
    if (rawPrompt.length > MAX_PROMPT_LENGTH) {
      return errorResponse(
        'invalid_input',
        `Instruction exceeds ${MAX_PROMPT_LENGTH} characters.`,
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

    const needsMask = maskBase64.length > 0;
    const needsRemoveBackground = editMode === 'bg_remove';

    let model = resolveModelForTask({
      operation: operationType,
      requestedModelId: requestedModel,
      needsMask,
      needsRemoveBackground,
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

    let bgBytes: Uint8Array | undefined;
    if (bgImagePath) {
      const { data: bgBlob } = await supabase.storage.from('ai-images').download(bgImagePath);
      if (bgBlob) {
        bgBytes = new Uint8Array(await bgBlob.arrayBuffer());
      }
    }

    const maskBytes = maskBase64 ? decodeBase64Bytes(maskBase64) : undefined;
    const generationId = crypto.randomUUID();
    const recordPrompt =
      editMode === 'bg_remove' ? 'Remove image background cleanly' : rawPrompt;

    await supabase.from('image_generations').insert({
      id: generationId,
      user_id: user.id,
      prompt: recordPrompt,
      negative_prompt: negativePrompt || null,
      model: model.id,
      provider: model.provider,
      operation_type: operationType,
      image_path: imagePath,
      status: 'processing',
    });

    const guardedInstruction =
      `${IDENTITY_PRESERVATION_GUARDRAIL}\n\n` +
      (editMode === 'bg_blur'
        ? `Apply a realistic DSLR bokeh blur ONLY to the background while keeping the foreground person/subject razor sharp and unchanged. ${rawPrompt}`
        : editMode === 'bg_replace' && bgBytes
        ? `Place the foreground person/subject from the first image seamlessly onto the background environment shown in the second image, matching lighting naturally without changing the person's face or body. ${rawPrompt}`
        : editMode === 'bg_replace'
        ? `Replace ONLY the background with: ${rawPrompt}. Keep the person/subject identity, face, hair edges, and clothing natural and unaltered.`
        : editMode === 'portrait_retouch'
        ? `Subtle natural portrait retouch keeping authentic skin texture and exact facial identity unchanged: ${rawPrompt}`
        : rawPrompt);

    async function invokeForModel(targetModel: typeof model): Promise<GeneratedOutputBinary[]> {
      if (targetModel.provider === 'cloudflare') {
        return await runCloudflareImage({
          modelId: targetModel.id,
          prompt: rawPrompt || 'Natural preserved subject photo edit',
          negativePrompt,
          sourceBytes,
          maskBytes,
        });
      }
      if (targetModel.provider === 'aihorde') {
        return await runAiHordeImage({
          prompt: rawPrompt || 'Natural portrait photo',
          negativePrompt,
          sourceBytes,
          maskBytes,
          postProcessing: editMode === 'bg_remove' ? ['strip_background'] : undefined,
        });
      }
      if (targetModel.provider === 'stability') {
        const stabilityMode =
          editMode === 'bg_remove'
            ? 'remove_bg'
            : editMode === 'object_remove' && maskBytes
            ? 'erase'
            : maskBytes
            ? 'inpaint'
            : editMode === 'object_remove'
            ? 'search_replace'
            : 'inpaint';
        return await runStabilityEditOrEnhance({
          mode: stabilityMode,
          sourceBytes,
          maskBytes,
          prompt: rawPrompt,
          searchPrompt: editMode === 'object_remove' ? rawPrompt : undefined,
          negativePrompt,
        });
      }
      if (targetModel.provider === 'openai') {
        return await runOpenAiEdit({
          modelId: targetModel.id,
          prompt: guardedInstruction,
          sourceBytes,
          maskBytes,
          transparentBg: editMode === 'bg_remove',
        });
      }
      return await runGeminiImage({
        modelId: targetModel.id,
        prompt: guardedInstruction,
        sourceBytes,
        sourceMime: sourceBlob.type || 'image/jpeg',
        secondaryBytes: bgBytes,
        secondaryMime: 'image/jpeg',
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
            operation: operationType,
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
          operation_type: operationType,
        },
      });
    } catch (providerErr) {
      const message =
        providerErr instanceof Error ? providerErr.message : 'Editing failed.';
      const status =
        providerErr instanceof ProviderApiError ? providerErr.status : 500;
      const code =
        providerErr instanceof ProviderApiError ? providerErr.code : 'edit_failed';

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
