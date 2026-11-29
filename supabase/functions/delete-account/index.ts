import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.119.2";

const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });

Deno.serve(async (req: Request) => {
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

  const { data: profile, error: profileError } = await admin
    .from("app_users")
    .select("player_id")
    .eq("user_id", user.id)
    .maybeSingle();
  if (profileError) return json(500, { error: "profile_lookup_failed" });

  const playerId = profile?.player_id as number | null | undefined;
  if (playerId != null) {
    // Historical team results remain useful to the other participants, but all
    // direct name references to the deleted account are anonymized first.
    const anonymized = "Silinmiş Oyuncu";
    const updates = [
      admin.from("match_players").update({ player_name: anonymized }).eq("player_snapshot_id", playerId),
      admin.from("match_events").update({ player_name: anonymized }).eq("player_snapshot_id", playerId),
      admin.from("match_events").update({ assist_player_name: anonymized }).eq("assist_player_snapshot_id", playerId),
      admin.from("match_events").update({ related_player_name: anonymized }).eq("related_player_snapshot_id", playerId),
      admin.from("matches").update({ mvp_player_id: null, mvp_player_name: null }).eq("mvp_player_id", playerId),
    ];
    const results = await Promise.all(updates);
    if (results.some((result) => result.error)) {
      return json(500, { error: "anonymization_failed" });
    }

    const { error: playerDeleteError } = await admin
      .from("players")
      .delete()
      .eq("id", playerId);
    if (playerDeleteError) return json(500, { error: "player_delete_failed" });
  }

  // FKs with ON DELETE CASCADE remove app_users, notifications, MVP votes,
  // reports and invites tied directly to the Auth user.
  const { error: deleteError } = await admin.auth.admin.deleteUser(user.id, false);
  if (deleteError) return json(500, { error: "auth_delete_failed" });

  return json(200, { ok: true });
});
