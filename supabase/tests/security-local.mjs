import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { createClient } from "@supabase/supabase-js";

function localUrl(key) {
  const url = new URL(process.env[key]);
  if (url.protocol !== "http:" || !["127.0.0.1", "[::1]"].includes(url.hostname)) {
    throw new Error(key + " precisa apontar para um serviço descartável em loopback");
  }
  return url.origin;
}

const supabaseUrl = localUrl("SISGERP_TEST_SUPABASE_URL");
const app = localUrl("SISGERP_TEST_APP_URL");
const anonKey = process.env.SISGERP_TEST_ANON_KEY;
const options = { auth: { persistSession: false, autoRefreshToken: false } };
const service = createClient(supabaseUrl, process.env.SISGERP_TEST_SERVICE_KEY, options);
const run = randomUUID();
const users = [];
const financialRows = [];
const reportObjects = [];
const backupObject = "sisgerp-test/" + run + ".json";
let backupUploaded = false;

function checked(result) {
  if (result.error) throw new Error(result.error.message);
  return result.data;
}

async function createUser(label, profile = {}) {
  const email = label + "-" + run + "@example.test";
  const password = randomUUID();
  const { user } = checked(await service.auth.admin.createUser({ email, password, email_confirm: true }));
  users.push(user.id);
  if (profile === null) {
    checked(await service.from("profiles").delete().eq("id", user.id));
  } else if (Object.keys(profile).length) {
    checked(await service.from("profiles").update(profile).eq("id", user.id));
  }

  const client = createClient(supabaseUrl, anonKey, options);
  const { session } = checked(await client.auth.signInWithPassword({ email, password }));
  assert.ok(session.access_token);
  return { client, id: user.id, token: session.access_token };
}

function call(actor, path, body, method = "POST") {
  return fetch(app + path, {
    headers: { Authorization: "Bearer " + actor.token, "Content-Type": "application/json" },
    redirect: "error",
    ...(body === undefined ? {} : { method, body: JSON.stringify(body) }),
  });
}

try {
  const operator = await createUser("operator");
  const peer = await createUser("peer");
  const admin = await createUser("admin", { role: "admin" });
  const inactive = await createUser("inactive", { active: false });
  const missing = await createUser("missing", null);
  const myProfile = await operator.client.from("profiles").update({ name: "Operador de teste" })
    .eq("id", operator.id).select("name").single();
  assert.equal(checked(myProfile).name, "Operador de teste");
  assert.deepEqual(checked(await operator.client.from("profiles").select("id").eq("id", peer.id)), []);
  for (const actor of [operator, admin, inactive]) {
    for (const change of [{ role: "superadmin" }, { active: true }]) {
      const result = await actor.client.from("profiles").update(change).eq("id", actor.id);
      assert.equal(result.error?.code, "42501");
    }
  }
  assert.equal((await call(admin, "/api/admin/users")).status, 200);
  assert.equal((await call(operator, "/api/admin/users")).status, 403);
  const adminUpdate = await call(admin, "/api/admin/users/" + peer.id, { name: "Perfil de homologação" }, "PATCH");
  assert.equal(adminUpdate.status, 200);
  const peerProfile = checked(await peer.client.from("profiles").select("name").eq("id", peer.id).single());
  assert.equal(peerProfile.name, "Perfil de homologação");
  for (const actor of [inactive, missing]) {
    assert.deepEqual(checked(await actor.client.from("profiles").select("id")), []);
    assert.deepEqual(checked(await actor.client.from("expenses").select("id").limit(1)), []);
    assert.ok([401, 403].includes((await call(actor, "/api/dashboard/overview")).status));
    assert.equal((await call(actor, "/api/releases")).status, 401);
  }

  for (const table of ["expenses", "revenues"]) {
    const { id } = checked(await operator.client.from(table).insert({
      description: "SISGERP " + run, date: "2026-01-05", amount: 1,
    }).select("id").single());
    financialRows.push({ table, id });
    assert.equal(Number(checked(await operator.client.from(table).update({ amount: 2 })
      .eq("id", id).select("amount").single()).amount), 2);
    assert.equal(checked(await operator.client.from(table).delete().eq("id", id)
      .select("id").single()).id, id);
  }

  const created = await call(operator, "/api/reports/jobs", {
    reportKey: "transactions", category: "Financeiro", periodStart: "2026-01-01",
    periodEnd: "2026-01-31", format: "CSV", useCache: true,
  });
  assert.equal(created.status, 200);
  const { job } = await created.json();
  const restricted = await operator.client.from("report_jobs").update({ status: "READY" }).eq("id", job.id);
  assert.equal(restricted.error?.code, "42501");

  const executed = await call(operator, "/api/reports/jobs/" + job.id + "/run", { useCache: false });
  assert.equal(executed.status, 200);
  const { job: ready } = await executed.json();
  assert.equal(ready.status, "READY");
  reportObjects.push(ready.storage_path);
  const link = await call(operator, "/api/reports/jobs/" + job.id + "/download");
  assert.equal(link.status, 200);
  const signed = new URL((await link.json()).url);
  assert.equal(signed.origin, supabaseUrl);
  assert.equal((await fetch(signed, { redirect: "error" })).status, 200);
  assert.equal((await call(peer, "/api/reports/jobs/" + job.id + "/download")).status, 400);
  const direct = await operator.client.storage.from("report-files").download(ready.storage_path);
  assert.ok(direct.error);

  for (const table of ["backups", "backup_schedules", "restore_jobs"]) {
    assert.equal((await admin.client.from(table).select("id").limit(1)).error?.code, "42501");
  }
  const buckets = checked(await service.storage.listBuckets());
  if (!buckets.some(({ id }) => id === "backups")) {
    checked(await service.storage.createBucket("backups", { public: false }));
  }
  checked(await service.storage.from("backups").upload(backupObject, "{}",
    { contentType: "application/json", upsert: false }));
  backupUploaded = true;
  checked(await service.storage.from("backups").download(backupObject));
  for (const client of [admin.client, operator.client, createClient(supabaseUrl, anonKey, options)]) {
    assert.ok((await client.storage.from("backups").download(backupObject)).error);
  }
  assert.equal((await call(admin, "/api/backup")).status, 404);
  console.log("JWT real: perfis, administração, CRUD financeiro, relatórios e backup suspenso.");
} finally {
  if (backupUploaded) checked(await service.storage.from("backups").remove([backupObject]));
  for (const { table, id } of financialRows) checked(await service.from(table).delete().eq("id", id));
  if (reportObjects.length) {
    checked(await service.from("report_cache").delete().in("storage_path", reportObjects));
    checked(await service.storage.from("report-files").remove(reportObjects));
  }
  if (users.length) checked(await service.from("report_jobs").delete().in("user_id", users));
  for (const id of users) checked(await service.auth.admin.deleteUser(id));
}
