import { z } from "zod";

import { deployedReleases } from "@/features/releases/catalog";
import { versionSchema } from "@/features/releases/schema.mjs";
import {
  getSupabaseServerClientWithAuth,
  getSupabaseServiceRoleClient,
} from "@/lib/supabase/server";

const versions = deployedReleases.map(({ version }) => version);
const knownVersions = new Set(versions);
const confirmationSchema = z.strictObject({
  versions: z.array(versionSchema).min(1).max(versions.length),
});

function json(body: object, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

async function authenticate(request: Request) {
  const token = request.headers.get("authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1];
  if (!token) return null;
  const supabase = getSupabaseServerClientWithAuth(token);
  if (!supabase) return null;
  const { data, error } = await supabase.auth.getUser(token);
  if (error || !data.user) return null;
  const { data: profile, error: profileError } = await supabase
    .from("profiles")
    .select("active")
    .eq("id", data.user.id)
    .maybeSingle();
  return profileError || profile?.active !== true ? null : { supabase, userId: data.user.id };
}

function unavailable() {
  return json({ message: "Novidades temporariamente indisponíveis." }, 503);
}

export async function GET(request: Request) {
  try {
    const session = await authenticate(request);
    if (!session) return json({ message: "Sessão inválida." }, 401);
    if (!versions.length) return json({ releases: [] });

    const { data, error } = await session.supabase
      .from("user_release_views")
      .select("version")
      .eq("user_id", session.userId);
    if (error) return unavailable();
    const viewed = new Set(data.map(({ version }) => version));
    return json({ releases: deployedReleases.filter(({ version }) => !viewed.has(version)) });
  } catch {
    return unavailable();
  }
}

export async function POST(request: Request) {
  try {
    const session = await authenticate(request);
    if (!session) return json({ message: "Sessão inválida." }, 401);
    const body = confirmationSchema.safeParse(await request.json().catch(() => null));
    if (!body.success || !body.data.versions.every((version) => knownVersions.has(version))) {
      return json({ message: "Versão inválida para confirmação." }, 400);
    }

    // Only the server can persist versions from the deployed catalog.
    const writer = getSupabaseServiceRoleClient();
    if (!writer) return unavailable();
    const { error } = await writer.from("user_release_views").upsert(
      [...new Set(body.data.versions)].map((version) => ({ user_id: session.userId, version })),
      { onConflict: "user_id,version", ignoreDuplicates: true },
    );
    if (error) return unavailable();
    return new Response(null, { status: 204, headers: { "Cache-Control": "private, no-store" } });
  } catch {
    return unavailable();
  }
}
