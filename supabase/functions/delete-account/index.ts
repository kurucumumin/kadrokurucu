import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.119.2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-community-id, x-region",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "content-type": "application/json; charset=utf-8" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRole = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization") ?? "";

  if (!supabaseUrl || !anonKey || !serviceRole || !authorization) {
    return json(401, { error: "unauthorized" });
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const admin = createClient(supabaseUrl, serviceRole, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: userData, error: userError } = await userClient.auth.getUser();
  const user = userData.user;
  if (userError || !user) return json(401, { error: "invalid_session" });

  // Collect Storage paths while the caller still has a valid auth.uid().
  const { data: videoRows, error: pathError } = await userClient.rpc(
    "my_goal_video_paths_for_account_delete_v214",
  );
  if (pathError) return json(500, { error: "video_lookup_failed" });

  const paths = (videoRows ?? [])
    .map((row: { path?: string }) => row.path)
    .filter((value: string | undefined): value is string => Boolean(value));
  if (paths.length > 0) {
    const { error: removeError } = await admin.storage.from("goal-videos").remove(paths);
    if (removeError) return json(500, { error: "video_delete_failed" });
  }

  // Deploy after the v3.2.0 migration. The Auth deletion trigger handles all
  // linked players and community succession atomically, including legacy rows.
  const { error: deleteError } = await admin.auth.admin.deleteUser(user.id, false);
  if (deleteError) return json(500, { error: "auth_delete_failed" });

  return json(200, { ok: true });
});
