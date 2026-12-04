import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-r6-timestamp, x-r6-signature",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(message));
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function timingSafeEqualHex(a: string, b: string): boolean {
  const cleanA = a.trim().toLowerCase();
  const cleanB = b.trim().toLowerCase();
  if (cleanA.length !== cleanB.length || cleanA.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < cleanA.length; i++) {
    diff |= cleanA.charCodeAt(i) ^ cleanB.charCodeAt(i);
  }
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "method_not_allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const hmacSecret = Deno.env.get("GATEWAY_HMAC_SECRET") ?? "";
    if (!supabaseUrl || !serviceRoleKey || !hmacSecret) {
      return new Response(JSON.stringify({ error: "server_misconfigured" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const tsHeader = req.headers.get("x-r6-timestamp") ?? "";
    const sigHeader = req.headers.get("x-r6-signature") ?? "";
    const tsNum = Number.parseInt(tsHeader, 10);
    const nowSec = Math.floor(Date.now() / 1000);

    if (!Number.isFinite(tsNum) || Math.abs(nowSec - tsNum) > 300) {
      return new Response(JSON.stringify({ error: "timestamp_out_of_window" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const rawBody = await req.text();
    const expectedSig = await hmacSha256Hex(hmacSecret, `${tsHeader}.${rawBody}`);
    if (!timingSafeEqualHex(sigHeader, expectedSig)) {
      return new Response(JSON.stringify({ error: "invalid_signature" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const payload = JSON.parse(rawBody);
    const provider = typeof payload?.provider === "string" ? payload.provider : "mock_satim";
    const externalEventId =
      typeof payload?.external_event_id === "string" ? payload.external_event_id : "";
    const attemptId = typeof payload?.attempt_id === "string" ? payload.attempt_id : "";
    const outcome = typeof payload?.outcome === "string" ? payload.outcome : "";

    if (!externalEventId || !attemptId || !["success", "failure"].includes(outcome)) {
      return new Response(JSON.stringify({ error: "invalid_webhook_payload" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey);
    const { data, error } = await adminClient.rpc("svc_process_gateway_event", {
      p_provider: provider,
      p_external_event_id: externalEventId,
      p_attempt_id: attemptId,
      p_outcome: outcome,
      p_raw_payload: payload,
    });

    if (error) {
      return new Response(JSON.stringify({ error: error.message }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ result: data }), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({ error: err instanceof Error ? err.message : "internal_error" }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});
