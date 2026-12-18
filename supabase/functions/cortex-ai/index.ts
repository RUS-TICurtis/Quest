import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { corsHeaders } from "../_shared/cors.ts";
import { verifyAuth } from "../_shared/supabase.ts";

let cachedWorkingTextModel: string | null = null;
let cachedWorkingAudioModel: string | null = null;

interface ContentPart {
  text?: string;
  inlineData?: { mimeType: string; data: string };
}

interface ContentTurn {
  role: string;
  parts: ContentPart[];
}

function hasAudioInput(contents: ContentTurn[]): boolean {
  return contents.some(
    (turn) =>
      Array.isArray(turn.parts) &&
      turn.parts.some((p) => Boolean(p?.inlineData?.data))
  );
}

function isGemmaModel(model: string): boolean {
  return model.toLowerCase().startsWith("gemma");
}

function buildPayload(
  model: string,
  contents: ContentTurn[],
  systemPrompt: string
): Record<string, unknown> {
  const gemma = isGemmaModel(model);

  // Gemma models may reject top-level systemInstruction; fold cleanly into first user turn.
  let effectiveContents = contents;
  if (gemma && systemPrompt) {
    effectiveContents = contents.map((turn, idx) => {
      if (idx === 0 && turn.role === "user") {
        const firstText = turn.parts?.[0]?.text ?? "";
        return {
          ...turn,
          parts: [
            { text: `${systemPrompt}\n\nUser message:\n${firstText}` },
            ...turn.parts.slice(1),
          ],
        };
      }
      return turn;
    });
  }

  const generationConfig: Record<string, unknown> = {
    temperature: 0.72,
    maxOutputTokens: 2048,
  };

  // Disable hidden thinking tokens on Gemini 2.5/3.x Flash models so they respond
  // in <1s and never burn maxOutputTokens on hidden thoughts (which caused cutoffs).
  if (!gemma && (model.includes("2.5") || model.includes("3."))) {
    generationConfig.thinkingConfig = { thinkingBudget: 0 };
  }

  return {
    ...(!gemma && systemPrompt
      ? { systemInstruction: { parts: [{ text: systemPrompt }] } }
      : {}),
    contents: effectiveContents,
    generationConfig,
  };
}

function buildModelWaterfall(needsAudio: boolean): string[] {
  const ordered: string[] = [];
  const cached = needsAudio ? cachedWorkingAudioModel : cachedWorkingTextModel;
  if (cached) ordered.push(cached);

  // High-quota Flash Lite models first (500 RPD, 15 RPM, multimodal audio+text)
  ordered.push(
    "gemini-3.5-flash-lite",
    "gemini-3.1-flash-lite",
    "gemini-2.5-flash-lite",
    "gemini-2.5-flash",
    "gemini-flash-latest"
  );

  // Effectively unlimited free-tier text fallback (14,400 RPD / 30 RPM)
  if (!needsAudio) {
    ordered.push("gemma-4-31b-it", "gemma-4-26b-it");
  }

  return Array.from(new Set(ordered));
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method Not Allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const user = await verifyAuth(req);
    if (user.is_anonymous) {
      return new Response(
        JSON.stringify({ error: "Forbidden: authenticated account required" }),
        {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
    if (!geminiApiKey) {
      return new Response(
        JSON.stringify({ error: "GEMINI_API_KEY is not configured on server" }),
        {
          status: 503,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const body = await req.json();
    const contents = body?.contents as ContentTurn[];
    const systemPrompt =
      typeof body?.systemPrompt === "string" ? body.systemPrompt : "";
    const wantsStream = body?.stream === true;

    if (!Array.isArray(contents) || contents.length === 0) {
      return new Response(
        JSON.stringify({ error: "Missing required parameter: contents" }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const needsAudio = hasAudioInput(contents);
    const models = buildModelWaterfall(needsAudio);

    // 1. Streaming SSE mode (sub-second time-to-first-token)
    if (wantsStream) {
      for (const model of models) {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:streamGenerateContent?alt=sse&key=${geminiApiKey}`;
        const payload = buildPayload(model, contents, systemPrompt);
        const upstream = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(payload),
        });

        if (!upstream.ok || !upstream.body) {
          console.warn(
            `[cortex-ai] Stream model ${model} returned ${upstream.status}`
          );
          continue;
        }

        if (needsAudio) {
          cachedWorkingAudioModel = model;
        } else {
          cachedWorkingTextModel = model;
        }

        const encoder = new TextEncoder();
        const decoder = new TextDecoder();
        const reader = upstream.body.getReader();

        const sseStream = new ReadableStream({
          async start(controller) {
            let buffer = "";
            try {
              while (true) {
                const { done, value } = await reader.read();
                if (done) break;
                buffer += decoder.decode(value, { stream: true });
                const lines = buffer.split("\n");
                buffer = lines.pop() ?? "";

                for (const line of lines) {
                  const trimmed = line.trim();
                  if (!trimmed.startsWith("data:")) continue;
                  const jsonStr = trimmed.slice(5).trim();
                  if (!jsonStr || jsonStr === "[DONE]") continue;
                  try {
                    const parsed = JSON.parse(jsonStr);
                    const delta =
                      parsed?.candidates?.[0]?.content?.parts?.[0]?.text;
                    if (typeof delta === "string" && delta.length > 0) {
                      controller.enqueue(
                        encoder.encode(
                          `data: ${JSON.stringify({ delta, model })}\n\n`
                        )
                      );
                    }
                  } catch {
                    // Ignore partial SSE JSON lines
                  }
                }
              }
              controller.enqueue(
                encoder.encode(`data: ${JSON.stringify({ done: true, model })}\n\n`)
              );
            } catch (streamErr) {
              console.error("[cortex-ai] SSE pipe error:", streamErr);
            } finally {
              controller.close();
            }
          },
        });

        return new Response(sseStream, {
          status: 200,
          headers: {
            ...corsHeaders,
            "Content-Type": "text/event-stream",
            "Cache-Control": "no-cache",
            Connection: "keep-alive",
          },
        });
      }
    }

    // 2. Non-streaming JSON mode (fallback or legacy callers)
    for (const model of models) {
      const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiApiKey}`;
      const payload = buildPayload(model, contents, systemPrompt);
      const res = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });

      if (!res.ok) {
        console.warn(`[cortex-ai] Model ${model} returned ${res.status}`);
        continue;
      }

      const data = await res.json();
      const rawText = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
      if (rawText) {
        if (needsAudio) {
          cachedWorkingAudioModel = model;
        } else {
          cachedWorkingTextModel = model;
        }
        return new Response(JSON.stringify({ text: rawText, model }), {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
    }

    return new Response(
      JSON.stringify({ error: "All Gemini models failed to generate a response" }),
      {
        status: 502,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : "Internal error";
    const status =
      message.startsWith("Unauthorized") || message.startsWith("Missing")
        ? 401
        : 500;
    return new Response(JSON.stringify({ error: message }), {
      status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
