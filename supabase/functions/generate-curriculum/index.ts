// Turns an uploaded syllabus into a curriculum draft. Callers must be teaching or
// admin members of the hub in x-hub-id; the AI key is the platform's (env).
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders as corsFor, preflight } from '../_shared/cors.ts';

const SYSTEM_PROMPT = `You are an expert curriculum designer for a tech and coding academy.

Your task is to convert the provided document into a structured learning curriculum.

Return ONLY a valid JSON object (no markdown, no explanation, no code fences) with this exact structure:
{
  "title": "Curriculum title derived from the document",
  "description": "1-2 sentence summary of what this curriculum covers",
  "tracks": [
    {
      "title": "Track title",
      "description": "What this track covers",
      "modules": [
        {
          "title": "Module title",
          "description": "What this module covers",
          "units": [
            {
              "title": "Unit title",
              "description": "What learners will study",
              "lessons": [
                { "title": "Lesson title", "content": "Key points or notes" }
              ]
            }
          ]
        }
      ]
    }
  ]
}

Hierarchy: Track > Module > Unit > Lesson. Extract ALL relevant content. Map existing structure (chapters, weeks, topics) logically.`;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const corsHeaders = corsFor(req);

  try {
    await requireHub(req, { roles: ['owner', 'admin', 'manager', 'staff'] });

    const apiKey = Deno.env.get('GOOGLE_AI_KEY');
    if (!apiKey) throw new Error('GOOGLE_AI_KEY not configured');

    const formData = await req.formData();
    const file = formData.get('file') as File | null;
    const instructions = (formData.get('instructions') as string | null) || '';

    if (!file) throw new Error('No file provided');

    const suffix = instructions.trim()
      ? `\n\nAdditional instructions from the tutor: ${instructions.trim()}`
      : '';

    const isPdf = file.type === 'application/pdf' || file.name.toLowerCase().endsWith('.pdf');

    let parts: unknown[];

    if (isPdf) {
      const buffer = await file.arrayBuffer();
      const bytes = new Uint8Array(buffer);
      let binary = '';
      const chunk = 0x8000;
      for (let i = 0; i < bytes.length; i += chunk) {
        binary += String.fromCharCode.apply(null, Array.from(bytes.subarray(i, i + chunk)) as any);
      }
      const base64 = btoa(binary);

      parts = [
        { inlineData: { mimeType: 'application/pdf', data: base64 } },
        { text: `Convert this document into a structured curriculum JSON.${suffix}` },
      ];
    } else {
      const text = await file.text();
      if (!text.trim()) throw new Error('File appears to be empty');
      parts = [{ text: `Document content:\n\n${text}\n\nConvert this into a structured curriculum JSON.${suffix}` }];
    }

    const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${apiKey}`;
    const geminiRequestInit = {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: SYSTEM_PROMPT }] },
        contents: [{ role: 'user', parts }],
        generationConfig: { responseMimeType: 'application/json' },
      }),
    };

    // Gemini's free-tier rate limit is per-minute and clears quickly, so a couple
    // of short backoff retries avoids surfacing a 429 to the user for a transient spike.
    const maxAttempts = 3;
    let aiRes = await fetch(geminiUrl, geminiRequestInit);
    for (let attempt = 2; aiRes.status === 429 && attempt <= maxAttempts; attempt++) {
      const waitSec = Number(aiRes.headers.get('retry-after')) || (attempt - 1) * 2;
      await new Promise(resolve => setTimeout(resolve, waitSec * 1000));
      aiRes = await fetch(geminiUrl, geminiRequestInit);
    }

    if (!aiRes.ok) {
      const errText = await aiRes.text();
      console.error(`Gemini API error ${aiRes.status}:`, errText);
      if (aiRes.status === 429) {
        return new Response(JSON.stringify({ error: 'Too many requests. Please try again in a moment.' }), {
          status: 429,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
      if (aiRes.status === 402 || aiRes.status === 403) {
        return new Response(JSON.stringify({ error: 'AI service is temporarily unavailable. Please contact your administrator.' }), {
          status: 503,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
      let geminiMessage = `Gemini ${aiRes.status}: ${errText.slice(0, 300)}`;
      try {
        const errJson = JSON.parse(errText);
        if (errJson.error?.message) geminiMessage = errJson.error.message;
      } catch { /* not JSON */ }
      throw new Error(geminiMessage);
    }

    const aiData = await aiRes.json();
    const rawText: string = aiData.candidates?.[0]?.content?.parts?.[0]?.text || '';
    const cleaned = rawText.replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();

    let structure: unknown;
    try {
      structure = JSON.parse(cleaned);
    } catch {
      throw new Error('AI returned invalid JSON. Try again or refine your instructions.');
    }

    return new Response(JSON.stringify({ structure }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err: unknown) {
    if (err instanceof HttpError) return errorResponse(err, corsHeaders);
    const message = err instanceof Error ? err.message : String(err);
    console.error('generate-curriculum error:', message);
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
