import { handleOptions, errorResponse, jsonResponse } from '../_shared/cors.ts';
import { requireAuthenticatedUser } from '../_shared/auth.ts';

Deno.serve(async (req: Request) => {
  const preflight = handleOptions(req);
  if (preflight) return preflight;

  const { auth, response } = await requireAuthenticatedUser(req);
  if (response || !auth) return response!;

  const { user, supabase } = auth;

  try {
    const body = await req.json();
    const id = typeof body.id === 'string' ? body.id.trim() : '';
    if (!id) {
      return errorResponse('invalid_input', 'Generation id is required.', 400);
    }

    const { data, error } = await supabase
      .from('image_generations')
      .select('*')
      .eq('id', id)
      .eq('user_id', user.id)
      .maybeSingle();

    if (error) {
      return errorResponse('db_error', error.message, 500);
    }
    if (!data) {
      return errorResponse('not_found', 'Generation record not found.', 404);
    }

    let signedOutputUrl = '';
    let signedSourceUrl = '';

    if (data.output_path) {
      const { data: outSigned } = await supabase.storage
        .from('ai-images')
        .createSignedUrl(data.output_path, 3600);
      signedOutputUrl = outSigned?.signedUrl ?? '';
    }
    if (data.image_path) {
      const { data: srcSigned } = await supabase.storage
        .from('ai-images')
        .createSignedUrl(data.image_path, 3600);
      signedSourceUrl = srcSigned?.signedUrl ?? '';
    }

    return jsonResponse({
      generation: {
        ...data,
        signed_url: signedOutputUrl,
        signed_source_url: signedSourceUrl,
      },
    });
  } catch (err) {
    return errorResponse('bad_request', String(err), 400);
  }
});
