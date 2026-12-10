// Supabase Edge Function: delete the currently authenticated user's account.
// Deploy with: supabase functions deploy delete-account

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });
  }

  const authorization = request.headers.get("Authorization");
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!authorization || !url || !anonKey || !serviceRoleKey) {
    return Response.json({ error: "Account deletion is not configured" }, { status: 500, headers: corsHeaders });
  }

  // Resolve the caller from their JWT. Never accept a user id from the client.
  const currentUser = await fetch(`${url}/auth/v1/user`, {
    headers: { Authorization: authorization, apikey: anonKey },
  });
  if (!currentUser.ok) {
    return Response.json({ error: "Please sign in again" }, { status: 401, headers: corsHeaders });
  }
  const { id } = await currentUser.json();
  if (typeof id !== "string" || id.length === 0) {
    return Response.json({ error: "Account could not be identified" }, { status: 401, headers: corsHeaders });
  }

  // Deleting auth.users cascades to pf_profiles and all account-bound records.
  const deleted = await fetch(`${url}/auth/v1/admin/users/${id}`, {
    method: "DELETE",
    headers: {
      Authorization: `Bearer ${serviceRoleKey}`,
      apikey: serviceRoleKey,
    },
  });
  if (!deleted.ok) {
    return Response.json({ error: "Account deletion failed. Please try again later." }, { status: 502, headers: corsHeaders });
  }
  return Response.json({ deleted: true }, { headers: corsHeaders });
});
