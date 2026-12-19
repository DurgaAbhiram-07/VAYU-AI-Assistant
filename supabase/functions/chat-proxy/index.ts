import { handleOptions, errorResponse, jsonResponse, corsHeaders } from '../_shared/cors.ts';
import { requireAuthenticatedUser } from '../_shared/auth.ts';

const DEFAULT_MODELS = [
  'gemini-flash-lite-latest',
  'gemini-3.1-flash-lite-preview',
  'gemini-flash-latest',
  'gemini-3-flash-preview',
];

async function emitAmundTrace(opts: {
  userId: string;
  model: string;
  promptPreview: string;
  replyPreview?: string;
  inputTokens?: number;
  outputTokens?: number;
  success: boolean;
  label: string;
  threadId?: string;
  startNs: number;
  endNs: number;
  errorMsg?: string;
}) {
  const amundKey = Deno.env.get('AMUND_API_KEY')?.trim() ?? '';
  if (!amundKey) return;

  const traceId = crypto.randomUUID().replaceAll('-', '');
  const rootId = crypto.randomUUID().replaceAll('-', '').slice(0, 16);
  const llmId = crypto.randomUUID().replaceAll('-', '').slice(0, 16);

  const payload = {
    resourceSpans: [{
      resource: {
        attributes: [
          { key: 'service.name', value: { stringValue: 'vayu-assistant' } },
          { key: 'amund.agent_version', value: { stringValue: '1.1.0' } },
          { key: 'telemetry.sdk.name', value: { stringValue: 'vayu-supabase-proxy' } },
        ],
      },
      scopeSpans: [{
        scope: { name: 'vayu.chat_proxy', version: '1.1.0' },
        spans: [
          {
            traceId,
            spanId: rootId,
            name: 'vayu-assistant-turn',
            kind: 1,
            startTimeUnixNano: String(opts.startNs),
            endTimeUnixNano: String(opts.endNs),
            attributes: [
              { key: 'amund.agent', value: { stringValue: 'vayu-assistant' } },
              { key: 'amund.span_type', value: { stringValue: 'agent' } },
              { key: 'gen_ai.operation.name', value: { stringValue: 'invoke_agent' } },
              { key: 'amund.outcome.success', value: { boolValue: opts.success } },
              { key: 'amund.outcome.label', value: { stringValue: opts.label } },
              { key: 'amund.user_id', value: { stringValue: opts.userId } },
              ...(opts.threadId ? [{ key: 'amund.thread_id', value: { stringValue: opts.threadId } }] : []),
            ],
            status: { code: opts.success ? 1 : 2, ...(opts.errorMsg ? { message: opts.errorMsg } : {}) },
          },
          {
            traceId,
            spanId: llmId,
            parentSpanId: rootId,
            name: 'gemini.generate_content',
            kind: 3,
            startTimeUnixNano: String(opts.startNs),
            endTimeUnixNano: String(opts.endNs),
            attributes: [
              { key: 'amund.span_type', value: { stringValue: 'llm' } },
              { key: 'gen_ai.operation.name', value: { stringValue: 'generate_content' } },
              { key: 'gen_ai.system', value: { stringValue: 'google_genai' } },
              { key: 'gen_ai.request.model', value: { stringValue: opts.model } },
              { key: 'gen_ai.response.model', value: { stringValue: opts.model } },
              ...(opts.inputTokens != null ? [{ key: 'gen_ai.usage.input_tokens', value: { intValue: String(opts.inputTokens) } }] : []),
              ...(opts.outputTokens != null ? [{ key: 'gen_ai.usage.output_tokens', value: { intValue: String(opts.outputTokens) } }] : []),
              {
                key: 'gen_ai.input.messages',
                value: { stringValue: JSON.stringify([{ role: 'user', content: opts.promptPreview }]) },
              },
              ...(opts.replyPreview
                ? [{
                    key: 'gen_ai.output.messages',
                    value: { stringValue: JSON.stringify([{ role: 'assistant', content: opts.replyPreview }]) },
                  }]
                : []),
            ],
            status: { code: opts.success ? 1 : 2 },
          },
        ],
      }],
    }],
  };

  try {
    await fetch('https://api.amundai.com/api/v1/otlp/v1/traces', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${amundKey}`,
        'Content-Type': 'application/json',
        'User-Agent': 'vayu-supabase-proxy/1.1.0',
      },
      body: JSON.stringify(payload),
    });
  } catch (_) {
    // Fail silent
  }
}

Deno.serve(async (req: Request) => {
  const preflight = handleOptions(req);
  if (preflight) return preflight;

  const { auth, response } = await requireAuthenticatedUser(req);
  if (response || !auth) return response!;

  const geminiKey = Deno.env.get('GEMINI_API_KEY')?.trim() ?? '';
  if (!geminiKey) {
    return errorResponse('server_misconfigured', 'GEMINI_API_KEY is not configured on backend.', 500);
  }

  try {
    const body = await req.json();
    const model = typeof body.model === 'string' && body.model.trim()
      ? body.model.trim()
      : DEFAULT_MODELS[0];
    const stream = body.stream === true;
    const threadId = typeof body.thread_id === 'string' ? body.thread_id : undefined;

    const payload: Record<string, unknown> = {
      contents: Array.isArray(body.contents) ? body.contents : [],
    };
    if (body.systemInstruction) payload.systemInstruction = body.systemInstruction;
    if (body.tools) payload.tools = body.tools;
    if (body.generationConfig) payload.generationConfig = body.generationConfig;

    const startNs = Date.now() * 1_000_000;
    const action = stream ? 'streamGenerateContent?alt=sse&' : 'generateContent?';
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:${action}key=${encodeURIComponent(geminiKey)}`;

    const upstream = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });

    if (!upstream.ok) {
      const errText = await upstream.text();
      await emitAmundTrace({
        userId: auth.user.id,
        model,
        promptPreview: JSON.stringify(body.contents ?? []).slice(0, 300),
        success: false,
        label: 'proxy_error',
        threadId,
        startNs,
        endNs: Date.now() * 1_000_000,
        errorMsg: `HTTP ${upstream.status}`,
      });
      return errorResponse('upstream_error', errText.slice(0, 500), upstream.status);
    }

    if (stream && upstream.body) {
      return new Response(upstream.body, {
        status: 200,
        headers: {
          ...corsHeaders(req),
          'Content-Type': 'text/event-stream; charset=utf-8',
          'Cache-Control': 'no-cache',
        },
      });
    }

    const data = await upstream.json();
    const usage = data?.usageMetadata;
    const parts = data?.candidates?.[0]?.content?.parts ?? [];
    const replyText = Array.isArray(parts)
      ? parts.map((p: Record<string, unknown>) => String(p?.text ?? '')).join('').trim()
      : '';

    await emitAmundTrace({
      userId: auth.user.id,
      model,
      promptPreview: JSON.stringify(body.contents ?? []).slice(0, 400),
      replyPreview: replyText.slice(0, 600),
      inputTokens: usage?.promptTokenCount,
      outputTokens: usage?.candidatesTokenCount,
      success: true,
      label: 'proxy_completed',
      threadId,
      startNs,
      endNs: Date.now() * 1_000_000,
    });

    return jsonResponse({ model, data }, 200, req);
  } catch (err) {
    return errorResponse(
      'internal_error',
      err instanceof Error ? err.message : 'Unexpected proxy error.',
      500,
    );
  }
});
