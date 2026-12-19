const crypto = require('crypto');

const ALLOWED_MODELS = [
  'gemini-flash-lite-latest',
  'gemini-3.1-flash-lite-preview',
  'gemini-flash-latest',
  'gemini-3-flash-preview',
];

function extractLastUserPreview(contents) {
  if (!Array.isArray(contents)) return '';
  for (let i = contents.length - 1; i >= 0; i--) {
    const turn = contents[i];
    if (turn && turn.role === 'user' && Array.isArray(turn.parts)) {
      const textPart = turn.parts.find((p) => typeof p?.text === 'string');
      if (textPart?.text) return String(textPart.text).slice(0, 500);
    }
  }
  return '';
}

function extractReplyPreview(data) {
  const parts = data?.candidates?.[0]?.content?.parts;
  if (!Array.isArray(parts)) return '';
  return parts
    .map((p) => (typeof p?.text === 'string' ? p.text : ''))
    .join('')
    .trim()
    .slice(0, 500);
}

async function emitAmundTrace(opts) {
  const amundKey = (process.env.AMUND_API_KEY || '').trim();
  if (!amundKey) return;

  const traceId = crypto.randomUUID().replaceAll('-', '');
  const rootId = crypto.randomUUID().replaceAll('-', '').slice(0, 16);
  const llmId = crypto.randomUUID().replaceAll('-', '').slice(0, 16);

  const payload = {
    resourceSpans: [
      {
        resource: {
          attributes: [
            { key: 'service.name', value: { stringValue: 'vayu-assistant' } },
            { key: 'amund.agent_version', value: { stringValue: '1.1.0' } },
            { key: 'telemetry.sdk.name', value: { stringValue: 'vayu-vercel-proxy' } },
          ],
        },
        scopeSpans: [
          {
            scope: { name: 'vayu.vercel_proxy', version: '1.1.0' },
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
                  ...(opts.threadId
                    ? [{ key: 'amund.thread_id', value: { stringValue: opts.threadId } }]
                    : []),
                ],
                status: {
                  code: opts.success ? 1 : 2,
                  ...(opts.errorMsg ? { message: opts.errorMsg } : {}),
                },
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
                  ...(opts.inputTokens != null
                    ? [{ key: 'gen_ai.usage.input_tokens', value: { intValue: String(opts.inputTokens) } }]
                    : []),
                  ...(opts.outputTokens != null
                    ? [{ key: 'gen_ai.usage.output_tokens', value: { intValue: String(opts.outputTokens) } }]
                    : []),
                  {
                    key: 'gen_ai.input.messages',
                    value: {
                      stringValue: JSON.stringify([
                        { role: 'user', content: opts.promptPreview || '(empty)' },
                      ]),
                    },
                  },
                  ...(opts.replyPreview
                    ? [
                        {
                          key: 'gen_ai.output.messages',
                          value: {
                            stringValue: JSON.stringify([
                              { role: 'assistant', content: opts.replyPreview },
                            ]),
                          },
                        },
                      ]
                    : []),
                ],
                status: { code: opts.success ? 1 : 2 },
              },
            ],
          },
        ],
      },
    ],
  };

  try {
    await fetch('https://api.amundai.com/api/v1/otlp/v1/traces', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${amundKey}`,
        'Content-Type': 'application/json',
        'User-Agent': 'vayu-vercel-proxy/1.1.0',
      },
      body: JSON.stringify(payload),
    });
  } catch (_) {
    // Fail silently so telemetry never blocks chat replies.
  }
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    return res.status(204).end();
  }

  if (req.method !== 'POST') {
    return res.status(405).json({ error: { message: 'Method not allowed' } });
  }

  const geminiKey = (process.env.GEMINI_API_KEY || '').trim();
  if (!geminiKey) {
    return res.status(500).json({
      error: {
        message: 'GEMINI_API_KEY is not configured in Vercel Environment Variables.',
      },
    });
  }

  try {
    const body = typeof req.body === 'string' ? JSON.parse(req.body) : req.body || {};
    const requestedModel = String(body.model || ALLOWED_MODELS[0]).trim();
    const model = ALLOWED_MODELS.includes(requestedModel)
      ? requestedModel
      : ALLOWED_MODELS[0];
    const threadId = body.thread_id ? String(body.thread_id) : undefined;

    const geminiPayload = {};
    if (body.contents) geminiPayload.contents = body.contents;
    if (body.systemInstruction) geminiPayload.systemInstruction = body.systemInstruction;
    if (body.tools) geminiPayload.tools = body.tools;
    if (body.generationConfig) geminiPayload.generationConfig = body.generationConfig;

    const startNs = Date.now() * 1_000_000;
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
      model,
    )}:generateContent?key=${encodeURIComponent(geminiKey)}`;

    const upstream = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(geminiPayload),
    });

    const data = await upstream.json();
    const endNs = Date.now() * 1_000_000;
    const promptPreview = extractLastUserPreview(body.contents);

    if (upstream.ok) {
      const usage = data?.usageMetadata || {};
      await emitAmundTrace({
        model,
        promptPreview,
        replyPreview: extractReplyPreview(data),
        inputTokens: usage.promptTokenCount,
        outputTokens: usage.candidatesTokenCount,
        success: true,
        label: 'done',
        threadId,
        startNs,
        endNs,
      });
      return res.status(200).json({ model, data });
    }

    const errMessage = data?.error?.message || `HTTP ${upstream.status}`;
    await emitAmundTrace({
      model,
      promptPreview,
      success: false,
      label: 'failed',
      threadId,
      startNs,
      endNs,
      errorMsg: errMessage,
    });
    return res.status(upstream.status).json(data);
  } catch (err) {
    return res.status(500).json({
      error: { message: err?.message || 'Unexpected proxy failure' },
    });
  }
};
