import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const ipHits = new Map<string, number[]>();
const emailHits = new Map<string, number[]>();

function isRateLimited(bucket: Map<string, number[]>, key: string, maxPerMin: number): boolean {
  const now = Date.now();
  const recent = (bucket.get(key) ?? []).filter((ts) => now - ts < 60_000);
  if (recent.length >= maxPerMin) {
    bucket.set(key, recent);
    return true;
  }
  recent.push(now);
  bucket.set(key, recent);
  return false;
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
    const clientIp =
      req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ||
      req.headers.get("cf-connecting-ip") ||
      "unknown";

    const body = await req.json().catch(() => null);
    if (!body || typeof body !== "object") {
      return new Response(JSON.stringify({ error: "invalid_json" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const eventSlug = typeof body.event_slug === "string" ? body.event_slug.trim() : "";
    const categoryId = typeof body.category_id === "string" ? body.category_id.trim() : "";
    const fullName = typeof body.full_name === "string" ? body.full_name.trim() : "";
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const institutionId =
      typeof body.institution_id === "string" && body.institution_id.trim().length > 0
        ? body.institution_id.trim()
        : null;
    const affiliationText =
      typeof body.affiliation_text === "string" ? body.affiliation_text.trim() : "";

    if (!eventSlug || !categoryId || fullName.length < 2 || !email.includes("@")) {
      return new Response(JSON.stringify({ error: "missing_or_invalid_fields" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (isRateLimited(ipHits, clientIp, 20) || isRateLimited(emailHits, email, 6)) {
      return new Response(JSON.stringify({ error: "rate_limited" }), {
        status: 429,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(JSON.stringify({ error: "server_misconfigured" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey);
    const { data, error } = await adminClient.rpc("svc_create_registration", {
      p_event_slug: eventSlug,
      p_category_id: categoryId,
      p_full_name: fullName,
      p_email: email,
      p_institution_id: institutionId,
      p_affiliation_text: affiliationText,
    });

    if (error || !Array.isArray(data) || data.length === 0) {
      const code = error?.code === "23505" ? 409 : 400;
      return new Response(
        JSON.stringify({ error: error?.message ?? "registration_failed" }),
        {
          status: code,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const row = data[0];
    const publicBase = (Deno.env.get("PUBLIC_BASE_URL") ?? "").replace(/\/$/, "");
    const query = row.attempt_id
      ? `attempt_id=${encodeURIComponent(row.attempt_id)}&token=${encodeURIComponent(row.access_token)}`
      : `token=${encodeURIComponent(row.access_token)}`;
    const payUrl = publicBase ? `${publicBase}/web-public/pay.html?${query}` : `./pay.html?${query}`;

    return new Response(
      JSON.stringify({
        registration_id: row.registration_id,
        attempt_id: row.attempt_id,
        access_token: row.access_token,
        amount_due: row.amount_due,
        currency: row.currency,
        status: row.status,
        pay_url: payUrl,
      }),
      {
        status: 201,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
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
