import { decodeBase64Bytes, encodeBytesToBase64 } from './rateLimit.ts';

export type ProviderId =
  | 'cloudflare'
  | 'huggingface'
  | 'pollinations'
  | 'aihorde'
  | 'gemini'
  | 'stability'
  | 'openai';

export type OperationType = 'generate' | 'edit' | 'enhance' | 'background';

export interface ImageModelDefinition {
  id: string;
  provider: ProviderId;
  displayName: string;
  description: string;
  operations: OperationType[];
  supportsNegativePrompt: boolean;
  supportsMaskInpainting: boolean;
  supportsRemoveBackground: boolean;
  supportsUpscale: boolean;
  supportsQualityOptions: boolean;
  maxOutputs: number;
  supportedAspectRatios: string[];
  tier: 'fast' | 'balanced' | 'pro' | 'specialized' | 'free';
}

export class ProviderApiError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(code: string, message: string, status = 502) {
    super(message);
    this.code = code;
    this.status = status;
  }
}

export const MODEL_CATALOG: ImageModelDefinition[] = [
  // === FREE NO-BILLING TIERS ===
  {
    id: 'cf-flux-1-schnell',
    provider: 'cloudflare',
    displayName: 'Cloudflare FLUX.1 Schnell (Free)',
    description: 'Fast no-billing image generation via Cloudflare Workers AI (10,000 free neurons/day).',
    operations: ['generate'],
    supportsNegativePrompt: false,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'free',
  },
  {
    id: 'cf-sdxl-base',
    provider: 'cloudflare',
    displayName: 'Cloudflare SDXL Base (Free)',
    description: 'High-resolution SDXL text-to-image with negative prompts (10,000 free neurons/day).',
    operations: ['generate'],
    supportsNegativePrompt: true,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'free',
  },
  {
    id: 'cf-sd-img2img',
    provider: 'cloudflare',
    displayName: 'Cloudflare SD Edit & Enhance (Free)',
    description: 'Free image-to-image editing and detail/lighting refinement without billing.',
    operations: ['edit', 'enhance', 'background'],
    supportsNegativePrompt: true,
    supportsMaskInpainting: true,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'free',
  },
  {
    id: 'hf-flux-1-schnell',
    provider: 'huggingface',
    displayName: 'Hugging Face FLUX.1 Schnell (Free)',
    description: 'Fast photorealistic FLUX generation via free Hugging Face account token (no card).',
    operations: ['generate'],
    supportsNegativePrompt: false,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'free',
  },
  {
    id: 'pollinations-flux',
    provider: 'pollinations',
    displayName: 'Pollinations FLUX (Free)',
    description: 'Free FLUX generation using a free Pollinations API key (no billing card needed).',
    operations: ['generate', 'edit', 'background'],
    supportsNegativePrompt: false,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'free',
  },
  {
    id: 'aihorde-community',
    provider: 'aihorde',
    displayName: 'AI Horde Free Community GPU',
    description: '100% free no-billing crowdsourced GPU network supporting Create, Edit, RealESRGAN Upscale & Strip Background.',
    operations: ['generate', 'edit', 'enhance', 'background'],
    supportsNegativePrompt: true,
    supportsMaskInpainting: true,
    supportsRemoveBackground: true,
    supportsUpscale: true,
    supportsQualityOptions: false,
    maxOutputs: 2,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'free',
  },

  // === OPTIONAL PAID / BILLED TIERS ===
  {
    id: 'gemini-2.5-flash-image',
    provider: 'gemini',
    displayName: 'Gemini 2.5 Flash Image',
    description: 'Google multimodal generation, editing & lighting (requires Gemini billing tier).',
    operations: ['generate', 'edit', 'enhance', 'background'],
    supportsNegativePrompt: false,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'fast',
  },
  {
    id: 'gemini-3.1-flash-image',
    provider: 'gemini',
    displayName: 'Gemini 3.1 Flash Image',
    description: 'High-clarity multimodal generation and reference editing (requires Gemini billing tier).',
    operations: ['generate', 'edit', 'enhance', 'background'],
    supportsNegativePrompt: false,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: true,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'balanced',
  },
  {
    id: 'gemini-3-pro-image',
    provider: 'gemini',
    displayName: 'Gemini 3 Pro Image',
    description: 'Pro-grade precision text rendering and complex editing (requires Gemini billing tier).',
    operations: ['generate', 'edit', 'enhance', 'background'],
    supportsNegativePrompt: false,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: true,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'pro',
  },
  {
    id: 'stability-sd35-core',
    provider: 'stability',
    displayName: 'Stable Image Core',
    description: 'Generation with negative prompts and style presets (requires STABILITY_API_KEY).',
    operations: ['generate'],
    supportsNegativePrompt: true,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'balanced',
  },
  {
    id: 'stability-edit-suite',
    provider: 'stability',
    displayName: 'Stability Edit & Cutout',
    description: 'Mask inpainting, object erase, and alpha background removal (requires STABILITY_API_KEY).',
    operations: ['edit', 'background'],
    supportsNegativePrompt: true,
    supportsMaskInpainting: true,
    supportsRemoveBackground: true,
    supportsUpscale: false,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'specialized',
  },
  {
    id: 'stability-upscale-conservative',
    provider: 'stability',
    displayName: 'Stability 4K Upscale',
    description: 'Fidelity-first upscaling up to 4K (requires STABILITY_API_KEY).',
    operations: ['enhance'],
    supportsNegativePrompt: true,
    supportsMaskInpainting: false,
    supportsRemoveBackground: false,
    supportsUpscale: true,
    supportsQualityOptions: false,
    maxOutputs: 1,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'specialized',
  },
  {
    id: 'gpt-image-2.5-sunburst',
    provider: 'openai',
    displayName: 'GPT Image 2.5 Sunburst',
    description: 'Multi-output generation and mask editing (requires OPENAI_API_KEY).',
    operations: ['generate', 'edit', 'background'],
    supportsMaskInpainting: true,
    supportsRemoveBackground: true,
    supportsQualityOptions: true,
    maxOutputs: 4,
    supportedAspectRatios: ['1:1', '3:4', '4:3', '9:16', '16:9'],
    tier: 'pro',
  },
];

export function isProviderConfigured(provider: ProviderId): boolean {
  switch (provider) {
    case 'cloudflare':
      return (
        (Deno.env.get('CLOUDFLARE_ACCOUNT_ID') ?? '').trim().length > 0 &&
        (Deno.env.get('CLOUDFLARE_API_TOKEN') ?? '').trim().length > 0
      );
    case 'huggingface':
      return (Deno.env.get('HF_TOKEN') ?? '').trim().length > 0;
    case 'pollinations':
      return (Deno.env.get('POLLINATIONS_API_KEY') ?? '').trim().length > 0;
    case 'aihorde':
      return true; // Always available free community network (uses AI_HORDE_API_KEY or public guest 0000000000)
    case 'gemini':
      return (Deno.env.get('GEMINI_API_KEY') ?? '').trim().length > 0;
    case 'stability':
      return (Deno.env.get('STABILITY_API_KEY') ?? '').trim().length > 0;
    case 'openai':
      return (Deno.env.get('OPENAI_API_KEY') ?? '').trim().length > 0;
  }
}

export function getConfiguredCatalog() {
  return MODEL_CATALOG.map((m) => ({
    ...m,
    available: isProviderConfigured(m.provider),
  }));
}

export interface RouteOptions {
  operation: OperationType;
  requestedModelId?: string;
  quality?: string;
  needsMask?: boolean;
  needsRemoveBackground?: boolean;
  needsUpscale?: boolean;
  requestedOutputs?: number;
}

export function resolveModelForTask(opts: RouteOptions): ImageModelDefinition {
  const catalog = getConfiguredCatalog();
  const available = catalog.filter((m) => m.available);

  if (opts.requestedModelId && opts.requestedModelId !== 'auto') {
    const manual = catalog.find((m) => m.id === opts.requestedModelId);
    if (!manual) {
      throw new ProviderApiError('unknown_model', `Unknown model: ${opts.requestedModelId}`, 400);
    }
    if (!manual.available) {
      throw new ProviderApiError(
        'provider_not_configured',
        `${manual.displayName} requires its Edge Function secret on Supabase.`,
        503,
      );
    }
    if (!manual.operations.includes(opts.operation)) {
      throw new ProviderApiError(
        'unsupported_operation',
        `${manual.displayName} does not support ${opts.operation}.`,
        422,
      );
    }
    return manual;
  }

  const candidates = available.filter((m) => m.operations.includes(opts.operation));

  if (opts.needsUpscale) {
    const upscaler =
      candidates.find((m) => m.id === 'stability-upscale-conservative') ??
      candidates.find((m) => m.supportsUpscale);
    if (upscaler) return upscaler;
  }

  if (opts.needsRemoveBackground) {
    const bgRemover =
      candidates.find((m) => m.id === 'stability-edit-suite') ??
      candidates.find((m) => m.id === 'gpt-image-2.5-sunburst') ??
      candidates.find((m) => m.supportsRemoveBackground);
    if (bgRemover) return bgRemover;
  }

  if (opts.needsMask) {
    const masker =
      candidates.find((m) => m.id === 'stability-edit-suite') ??
      candidates.find((m) => m.id === 'cf-sd-img2img') ??
      candidates.find((m) => m.supportsMaskInpainting);
    if (masker) return masker;
  }

  if ((opts.requestedOutputs ?? 1) > 1) {
    const multi = candidates.find((m) => m.maxOutputs >= (opts.requestedOutputs ?? 1));
    if (multi) return multi;
  }

  // Prefer fast free no-billing tiers first, then specialized/paid tiers if configured,
  // then AI Horde zero-key free fallback.
  const priorityOrder = [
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

  for (const id of priorityOrder) {
    const found = candidates.find((m) => m.id === id);
    if (found) return found;
  }

  return candidates[0];
}

export const IDENTITY_PRESERVATION_GUARDRAIL =
  'CRITICAL FACE & SUBJECT PRESERVATION: Keep the original person\'s identity completely unchanged. ' +
  'Do NOT alter facial structure, eyes, eyebrows, nose, lips, jawline, beard, hairstyle, skin texture, expression, age, or body proportions unless explicitly asked. ' +
  'Only modify the requested area, lighting, color, or background naturally while preserving original clothing and pose.';

export interface GeneratedOutputBinary {
  bytes: Uint8Array;
  mimeType: string;
}

function mapDimensions(aspectRatio?: string): { width: number; height: number } {
  switch (aspectRatio) {
    case '3:4':
      return { width: 768, height: 1024 };
    case '4:3':
      return { width: 1024, height: 768 };
    case '9:16':
      return { width: 576, height: 1024 };
    case '16:9':
      return { width: 1024, height: 576 };
    default:
      return { width: 1024, height: 1024 };
  }
}

function mapHordeDimensions(aspectRatio?: string): { width: number; height: number } {
  switch (aspectRatio) {
    case '3:4':
      return { width: 512, height: 704 };
    case '4:3':
      return { width: 704, height: 512 };
    case '9:16':
      return { width: 512, height: 896 };
    case '16:9':
      return { width: 896, height: 512 };
    default:
      return { width: 512, height: 512 };
  }
}

const STABILITY_STYLE_MAP: Record<string, string> = {
  photorealistic: 'photographic',
  cinematic: 'cinematic',
  dslr: 'photographic',
  portrait: 'photographic',
  landscape: 'photographic',
  'product photography': 'photographic',
  anime: 'anime',
  '3d': '3d-model',
  'digital art': 'digital-art',
  minimalist: 'line-art',
};

function mapProviderFailure(status: number, bodyText: string, providerName: string): ProviderApiError {
  if (status === 401 || status === 403) {
    return new ProviderApiError(
      'provider_auth_error',
      `${providerName} credentials were rejected by the upstream service.`,
      502,
    );
  }
  if (status === 402) {
    return new ProviderApiError(
      'insufficient_credits',
      `${providerName} requires billing or credits.`,
      402,
    );
  }
  if (status === 429) {
    return new ProviderApiError(
      'rate_limited',
      `${providerName} rate limit or billing quota reached.`,
      429,
    );
  }
  return new ProviderApiError(
    'provider_error',
    `${providerName} returned HTTP ${status}: ${bodyText.slice(0, 220)}`,
    502,
  );
}

// === CLOUDFLARE WORKERS AI (10,000 FREE NEURONS/DAY, NO CREDIT CARD) ===
export async function runCloudflareImage(params: {
  modelId: string;
  prompt: string;
  negativePrompt?: string;
  aspectRatio?: string;
  sourceBytes?: Uint8Array;
  maskBytes?: Uint8Array;
}): Promise<GeneratedOutputBinary[]> {
  const accountId = (Deno.env.get('CLOUDFLARE_ACCOUNT_ID') ?? '').trim();
  const token = (Deno.env.get('CLOUDFLARE_API_TOKEN') ?? '').trim();
  const dims = mapDimensions(params.aspectRatio);

  let cfModel = '@cf/black-forest-labs/flux-1-schnell';
  const payload: Record<string, unknown> = { prompt: params.prompt };

  if (params.sourceBytes && params.maskBytes) {
    cfModel = '@cf/runwayml/stable-diffusion-v1-5-inpainting';
    payload.image_b64 = encodeBytesToBase64(params.sourceBytes);
    payload.mask = Array.from(params.maskBytes);
    payload.num_steps = 20;
    payload.strength = 0.75;
    if (params.negativePrompt) payload.negative_prompt = params.negativePrompt;
  } else if (params.sourceBytes) {
    cfModel = '@cf/runwayml/stable-diffusion-v1-5-img2img';
    payload.image_b64 = encodeBytesToBase64(params.sourceBytes);
    payload.num_steps = 20;
    payload.strength = 0.45;
    if (params.negativePrompt) payload.negative_prompt = params.negativePrompt;
  } else if (params.modelId === 'cf-sdxl-base') {
    cfModel = '@cf/stabilityai/stable-diffusion-xl-base-1.0';
    payload.width = dims.width;
    payload.height = dims.height;
    payload.num_steps = 20;
    payload.guidance = 7.5;
    if (params.negativePrompt) payload.negative_prompt = params.negativePrompt;
  } else {
    payload.steps = 4;
  }

  const resp = await fetch(
    `https://api.cloudflare.com/client/v4/accounts/${encodeURIComponent(accountId)}/ai/run/${cfModel}`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(payload),
    },
  );

  if (!resp.ok) {
    throw mapProviderFailure(resp.status, await resp.text(), 'Cloudflare Workers AI');
  }

  const ct = resp.headers.get('content-type') ?? '';
  if (ct.includes('application/json')) {
    const json = await resp.json();
    const b64 = json?.result?.image ?? json?.image;
    if (!b64) {
      throw new ProviderApiError('no_image_returned', 'Cloudflare returned no image.', 502);
    }
    return [{ bytes: decodeBase64Bytes(b64), mimeType: 'image/jpeg' }];
  }

  return [{ bytes: new Uint8Array(await resp.arrayBuffer()), mimeType: 'image/png' }];
}

// === HUGGING FACE FREE INFERENCE ROUTER (NO BILLING CARD) ===
export async function runHuggingFaceImage(params: {
  prompt: string;
}): Promise<GeneratedOutputBinary[]> {
  const token = (Deno.env.get('HF_TOKEN') ?? '').trim();
  const resp = await fetch(
    'https://router.huggingface.co/hf-inference/models/black-forest-labs/FLUX.1-schnell',
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        inputs: params.prompt,
        parameters: { num_inference_steps: 4, guidance_scale: 0.0 },
      }),
    },
  );

  if (!resp.ok) {
    throw mapProviderFailure(resp.status, await resp.text(), 'Hugging Face');
  }

  const ct = resp.headers.get('content-type') || 'image/jpeg';
  return [{ bytes: new Uint8Array(await resp.arrayBuffer()), mimeType: ct }];
}

// === POLLINATIONS FREE TIER (gen.pollinations.ai) ===
export async function runPollinationsImage(params: {
  prompt: string;
  aspectRatio?: string;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('POLLINATIONS_API_KEY') ?? '').trim();
  const dims = mapDimensions(params.aspectRatio);
  const url =
    `https://gen.pollinations.ai/image/${encodeURIComponent(params.prompt)}?model=flux&width=${dims.width}&height=${dims.height}&nologo=true`;

  const resp = await fetch(url, {
    headers: { Authorization: `Bearer ${apiKey}` },
  });
  if (!resp.ok) {
    throw mapProviderFailure(resp.status, await resp.text(), 'Pollinations');
  }
  const ct = resp.headers.get('content-type') || 'image/jpeg';
  return [{ bytes: new Uint8Array(await resp.arrayBuffer()), mimeType: ct }];
}

// === AI HORDE FREE COMMUNITY NETWORK (ZERO API KEY / ZERO BILLING) ===
export async function runAiHordeImage(params: {
  prompt: string;
  negativePrompt?: string;
  aspectRatio?: string;
  sourceBytes?: Uint8Array;
  maskBytes?: Uint8Array;
  postProcessing?: string[];
  n?: number;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('AI_HORDE_API_KEY') ?? '').trim() || '0000000000';
  const dims = mapHordeDimensions(params.aspectRatio);

  const combinedPrompt = params.negativePrompt?.trim()
    ? `${params.prompt} ### ${params.negativePrompt.trim()}`
    : params.prompt;

  const body: Record<string, unknown> = {
    prompt: combinedPrompt,
    nsfw: false,
    params: {
      width: dims.width,
      height: dims.height,
      steps: 18,
      n: Math.min(Math.max(params.n ?? 1, 1), 2),
      ...(params.sourceBytes ? { denoising_strength: 0.45 } : {}),
      ...(params.postProcessing && params.postProcessing.length > 0
        ? { post_processing: params.postProcessing }
        : {}),
    },
  };

  if (params.sourceBytes) {
    body.source_image = encodeBytesToBase64(params.sourceBytes);
    body.source_processing = params.maskBytes ? 'inpainting' : 'img2img';
    if (params.maskBytes) {
      body.source_mask = encodeBytesToBase64(params.maskBytes);
    }
  }

  const submitResp = await fetch('https://aihorde.net/api/v2/generate/async', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: apiKey,
      'Client-Agent': 'VAYU:1.0:supabase-edge',
    },
    body: JSON.stringify(body),
  });

  if (!submitResp.ok) {
    throw mapProviderFailure(submitResp.status, await submitResp.text(), 'AI Horde');
  }
  const submitted = await submitResp.json();
  const jobId = submitted?.id;
  if (!jobId) {
    throw new ProviderApiError('provider_error', 'AI Horde did not return a job id.', 502);
  }

  // Poll up to ~48s inside the Edge Function
  for (let i = 0; i < 16; i++) {
    await new Promise((r) => setTimeout(r, 3000));
    const stResp = await fetch(`https://aihorde.net/api/v2/generate/status/${jobId}`);
    if (!stResp.ok) continue;
    const st = await stResp.json();
    if (st.done && Array.isArray(st.generations) && st.generations.length > 0) {
      const outputs: GeneratedOutputBinary[] = [];
      for (const gen of st.generations) {
        if (typeof gen.img === 'string') {
          if (gen.img.startsWith('http')) {
            const imgResp = await fetch(gen.img);
            if (imgResp.ok) {
              outputs.push({
                bytes: new Uint8Array(await imgResp.arrayBuffer()),
                mimeType: imgResp.headers.get('content-type') || 'image/webp',
              });
            }
          } else {
            outputs.push({
              bytes: decodeBase64Bytes(gen.img),
              mimeType: 'image/webp',
            });
          }
        }
      }
      if (outputs.length > 0) return outputs;
    }
    if (st.faulted) {
      throw new ProviderApiError('provider_error', 'AI Horde generation faulted.', 502);
    }
  }

  throw new ProviderApiError(
    'queue_busy',
    'AI Horde free community queue is currently busy. Configure Cloudflare Workers AI (10,000 free neurons/day, no card) for 3-second generation.',
    504,
  );
}

// === GEMINI / STABILITY / OPENAI PAID ADAPTERS ===
export async function runGeminiImage(params: {
  modelId: string;
  prompt: string;
  aspectRatio?: string;
  quality?: string;
  sourceBytes?: Uint8Array;
  sourceMime?: string;
  secondaryBytes?: Uint8Array;
  secondaryMime?: string;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('GEMINI_API_KEY') ?? '').trim();
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(params.modelId)}:generateContent?key=${encodeURIComponent(apiKey)}`;

  const parts: Array<Record<string, unknown>> = [];
  if (params.sourceBytes) {
    parts.push({
      inlineData: {
        mimeType: params.sourceMime ?? 'image/jpeg',
        data: encodeBytesToBase64(params.sourceBytes),
      },
    });
  }
  if (params.secondaryBytes) {
    parts.push({
      inlineData: {
        mimeType: params.secondaryMime ?? 'image/jpeg',
        data: encodeBytesToBase64(params.secondaryBytes),
      },
    });
  }
  parts.push({ text: params.prompt });

  const imageConfig: Record<string, string> = {};
  if (params.aspectRatio) {
    imageConfig.aspectRatio = params.aspectRatio;
  }
  if (
    (params.modelId === 'gemini-3.1-flash-image' || params.modelId === 'gemini-3-pro-image') &&
    (params.quality === 'high' || params.quality === 'hd')
  ) {
    imageConfig.imageSize = '2K';
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 55_000);
  try {
    const resp = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      signal: controller.signal,
      body: JSON.stringify({
        contents: [{ role: 'user', parts }],
        generationConfig: {
          responseModalities: ['IMAGE'],
          ...(Object.keys(imageConfig).length > 0 ? { imageConfig } : {}),
        },
      }),
    });

    const text = await resp.text();
    if (!resp.ok) {
      throw mapProviderFailure(resp.status, text, 'Gemini Image');
    }

    const parsed = JSON.parse(text);
    const outParts = parsed?.candidates?.[0]?.content?.parts ?? [];
    const results: GeneratedOutputBinary[] = [];
    for (const part of outParts) {
      if (part?.inlineData?.data) {
        results.push({
          bytes: decodeBase64Bytes(part.inlineData.data),
          mimeType: part.inlineData.mimeType || 'image/png',
        });
      }
    }

    if (results.length === 0) {
      throw new ProviderApiError(
        'no_image_returned',
        'Gemini returned no image output.',
        422,
      );
    }
    return results;
  } catch (err) {
    if (err instanceof ProviderApiError) throw err;
    if ((err as Error)?.name === 'AbortError') {
      throw new ProviderApiError('timeout', 'Gemini Image request timed out.', 504);
    }
    throw new ProviderApiError('provider_error', String(err), 502);
  } finally {
    clearTimeout(timer);
  }
}

export async function runStabilityGenerate(params: {
  prompt: string;
  negativePrompt?: string;
  aspectRatio?: string;
  stylePreset?: string;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('STABILITY_API_KEY') ?? '').trim();
  const form = new FormData();
  form.append('prompt', params.prompt);
  if (params.negativePrompt?.trim()) {
    form.append('negative_prompt', params.negativePrompt.trim());
  }
  if (params.aspectRatio) {
    form.append('aspect_ratio', params.aspectRatio);
  }
  const mappedStyle = params.stylePreset
    ? STABILITY_STYLE_MAP[params.stylePreset.toLowerCase()]
    : undefined;
  if (mappedStyle) {
    form.append('style_preset', mappedStyle);
  }
  form.append('output_format', 'png');

  const resp = await fetch('https://api.stability.ai/v2beta/stable-image/generate/core', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      Accept: 'image/*',
    },
    body: form,
  });

  if (!resp.ok) {
    throw mapProviderFailure(resp.status, await resp.text(), 'Stability AI');
  }
  return [{ bytes: new Uint8Array(await resp.arrayBuffer()), mimeType: 'image/png' }];
}

export async function runStabilityEditOrEnhance(params: {
  mode: 'inpaint' | 'erase' | 'remove_bg' | 'search_replace' | 'upscale';
  sourceBytes: Uint8Array;
  maskBytes?: Uint8Array;
  prompt?: string;
  searchPrompt?: string;
  negativePrompt?: string;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('STABILITY_API_KEY') ?? '').trim();
  const endpointMap: Record<string, string> = {
    inpaint: 'https://api.stability.ai/v2beta/stable-image/edit/inpaint',
    erase: 'https://api.stability.ai/v2beta/stable-image/edit/erase',
    remove_bg: 'https://api.stability.ai/v2beta/stable-image/edit/remove-background',
    search_replace: 'https://api.stability.ai/v2beta/stable-image/edit/search-and-replace',
    upscale: 'https://api.stability.ai/v2beta/stable-image/upscale/conservative',
  };

  const form = new FormData();
  form.append('image', new Blob([params.sourceBytes], { type: 'image/png' }), 'source.png');
  if (params.maskBytes) {
    form.append('mask', new Blob([params.maskBytes], { type: 'image/png' }), 'mask.png');
  }
  if (params.prompt && params.mode !== 'remove_bg' && params.mode !== 'erase') {
    form.append('prompt', params.prompt);
  }
  if (params.searchPrompt && params.mode === 'search_replace') {
    form.append('search_prompt', params.searchPrompt);
  }
  if (params.negativePrompt && params.mode !== 'remove_bg' && params.mode !== 'erase') {
    form.append('negative_prompt', params.negativePrompt);
  }
  form.append('output_format', 'png');

  const resp = await fetch(endpointMap[params.mode], {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      Accept: 'image/*',
    },
    body: form,
  });

  if (!resp.ok) {
    throw mapProviderFailure(resp.status, await resp.text(), 'Stability AI');
  }
  return [{ bytes: new Uint8Array(await resp.arrayBuffer()), mimeType: 'image/png' }];
}

function mapOpenAiSize(aspectRatio?: string): string {
  switch (aspectRatio) {
    case '3:4':
    case '9:16':
      return '1024x1536';
    case '4:3':
    case '16:9':
      return '1536x1024';
    default:
      return '1024x1024';
  }
}

export async function runOpenAiGenerate(params: {
  modelId: string;
  prompt: string;
  aspectRatio?: string;
  quality?: string;
  n?: number;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('OPENAI_API_KEY') ?? '').trim();
  const count = Math.min(Math.max(params.n ?? 1, 1), 4);
  const resp = await fetch('https://api.openai.com/v1/images/generations', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      model: params.modelId,
      prompt: params.prompt,
      n: count,
      size: mapOpenAiSize(params.aspectRatio),
      ...(params.quality === 'high' || params.quality === 'hd' ? { quality: 'high' } : {}),
    }),
  });

  const text = await resp.text();
  if (!resp.ok) {
    throw mapProviderFailure(resp.status, text, 'OpenAI Images');
  }
  const json = JSON.parse(text);
  const items = json?.data ?? [];
  const outputs: GeneratedOutputBinary[] = [];
  for (const item of items) {
    if (item.b64_json) {
      outputs.push({ bytes: decodeBase64Bytes(item.b64_json), mimeType: 'image/png' });
    } else if (item.url) {
      const imgResp = await fetch(item.url);
      if (imgResp.ok) {
        outputs.push({ bytes: new Uint8Array(await imgResp.arrayBuffer()), mimeType: 'image/png' });
      }
    }
  }
  if (outputs.length === 0) {
    throw new ProviderApiError('no_image_returned', 'OpenAI returned no image outputs.', 502);
  }
  return outputs;
}

export async function runOpenAiEdit(params: {
  modelId: string;
  prompt: string;
  sourceBytes: Uint8Array;
  maskBytes?: Uint8Array;
  transparentBg?: boolean;
}): Promise<GeneratedOutputBinary[]> {
  const apiKey = (Deno.env.get('OPENAI_API_KEY') ?? '').trim();
  const form = new FormData();
  form.append('model', params.modelId);
  form.append('prompt', params.prompt);
  form.append('image', new Blob([params.sourceBytes], { type: 'image/png' }), 'source.png');
  if (params.maskBytes) {
    form.append('mask', new Blob([params.maskBytes], { type: 'image/png' }), 'mask.png');
  }
  if (params.transparentBg) {
    form.append('background', 'transparent');
  }

  const resp = await fetch('https://api.openai.com/v1/images/edits', {
    method: 'POST',
    headers: { Authorization: `Bearer ${apiKey}` },
    body: form,
  });

  const text = await resp.text();
  if (!resp.ok) {
    throw mapProviderFailure(resp.status, text, 'OpenAI Images');
  }
  const json = JSON.parse(text);
  const item = json?.data?.[0];
  if (item?.b64_json) {
    return [{ bytes: decodeBase64Bytes(item.b64_json), mimeType: 'image/png' }];
  }
  if (item?.url) {
    const imgResp = await fetch(item.url);
    if (imgResp.ok) {
      return [{ bytes: new Uint8Array(await imgResp.arrayBuffer()), mimeType: 'image/png' }];
    }
  }
  throw new ProviderApiError('no_image_returned', 'OpenAI returned no edited image.', 502);
}
