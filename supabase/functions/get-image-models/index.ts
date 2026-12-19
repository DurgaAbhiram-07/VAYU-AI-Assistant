import { handleOptions, jsonResponse } from '../_shared/cors.ts';
import { requireAuthenticatedUser } from '../_shared/auth.ts';
import { getConfiguredCatalog, isProviderConfigured } from '../_shared/providers.ts';

Deno.serve(async (req: Request) => {
  const preflight = handleOptions(req);
  if (preflight) return preflight;

  const { response } = await requireAuthenticatedUser(req);
  if (response) return response;

  const models = getConfiguredCatalog();
  const providers = {
    cloudflare: isProviderConfigured('cloudflare'),
    huggingface: isProviderConfigured('huggingface'),
    pollinations: isProviderConfigured('pollinations'),
    aihorde: isProviderConfigured('aihorde'),
    gemini: isProviderConfigured('gemini'),
    stability: isProviderConfigured('stability'),
    openai: isProviderConfigured('openai'),
  };

  return jsonResponse({
    models,
    providers,
    configuredCount: models.filter((m) => m.available).length,
  });
});
