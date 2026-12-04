import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const hmacSecret = Deno.env.get("GATEWAY_HMAC_SECRET") ?? "";

  if (!supabaseUrl || !serviceRoleKey) {
    return new Response(JSON.stringify({ error: "server_misconfigured" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey);

  try {
    if (req.method === "GET") {
      const url = new URL(req.url);
      const attemptId = url.searchParams.get("attempt_id")?.trim() ?? "";
      if (!attemptId) {
        return new Response(JSON.stringify({ error: "attempt_id_required" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const { data, error } = await adminClient.rpc("svc_get_attempt_info", {
        p_attempt_id: attemptId,
      });

      if (error || !Array.isArray(data) || data.length === 0) {
        return new Response(JSON.stringify({ error: error?.message ?? "attempt_not_found" }), {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      return new Response(JSON.stringify(data[0]), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (req.method === "POST") {
      if (!hmacSecret) {
        return new Response(JSON.stringify({ error: "gateway_secret_missing" }), {
          status: 500,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const body = await req.json().catch(() => null);
      const attemptId = typeof body?.attempt_id === "string" ? body.attempt_id.trim() : "";
      const outcome = typeof body?.outcome === "string" ? body.outcome.trim() : "";
      const eventId =
        typeof body?.event_id === "string" && body.event_id.trim().length > 0
          ? body.event_id.trim()
          : `evt-${crypto.randomUUID()}`;

      if (!attemptId || !["success", "failure", "no_response"].includes(outcome)) {
        return new Response(JSON.stringify({ error: "invalid_request" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      // Fetch authoritative attempt info from DB (never trust client amount)
      const { data: infoRows, error: infoErr } = await adminClient.rpc("svc_get_attempt_info", {
        p_attempt_id: attemptId,
      });
      if (infoErr || !Array.isArray(infoRows) || infoRows.length === 0) {
        return new Response(JSON.stringify({ error: "attempt_not_found" }), {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      if (outcome === "no_response") {
        return new Response(
          JSON.stringify({
            ok: true,
            outcome: "no_response",
            forwarded: false,
            message: "Aucune réponse transmise par la passerelle simulée.",
          }),
          {
            status: 202,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          },
        );
      }

      const payloadObj = {
        provider: "mock_satim",
        external_event_id: eventId,
        attempt_id: attemptId,
        outcome,
        amount: infoRows[0].amount,
        currency: infoRows[0].currency,
        provider_ref: `SATIM-${attemptId.replaceAll("-", "").slice(0, 8).toUpperCase()}`,
      };
      const rawBody = JSON.stringify(payloadObj);
      const timestamp = Math.floor(Date.now() / 1000).toString();
      const signature = await hmacSha256Hex(hmacSecret, `${timestamp}.${rawBody}`);

      const webhookUrl = `${supabaseUrl.replace(/\/$/, "")}/functions/v1/payment-webhook`;
      const webhookHeaders: Record<string, string> = {
        "Content-Type": "application/json",
        "x-r6-timestamp": timestamp,
        "x-r6-signature": signature,
      };
      if (anonKey) {
        webhookHeaders["apikey"] = anonKey;
        webhookHeaders["Authorization"] = `Bearer ${anonKey}`;
      }

      const webhookRes = await fetch(webhookUrl, {
        method: "POST",
        headers: webhookHeaders,
        body: rawBody,
      });
      const webhookJson = await webhookRes.json().catch(() => ({}));

      return new Response(
        JSON.stringify({
          ok: webhookRes.ok,
          outcome,
          forwarded: true,
          external_event_id: eventId,
          webhook_status: webhookRes.status,
          webhook_result: webhookJson,
        }),
        {
          status: webhookRes.ok ? 200 : 502,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    return new Response(JSON.stringify({ error: "method_not_allowed" }), {
      status: 405,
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
