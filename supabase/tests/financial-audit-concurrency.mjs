import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";

const port = Number(process.env.SISGERP_TEST_PG_PORT);
if (!Number.isInteger(port) || port < 1024 || port > 65535) {
  throw new Error("Informe a porta do PostgreSQL descartável em SISGERP_TEST_PG_PORT.");
}

function start(sql, readyMarker) {
  const child = spawn("psql", [
    "-X", "-qAt", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1",
    "-p", String(port), "-U", "postgres", "-d", "postgres",
  ]);
  let output = "";
  let errors = "";
  let ready;
  const started = new Promise((resolve) => { ready = resolve; });
  child.stdout.setEncoding("utf8");
  child.stdout.on("data", (chunk) => {
    output += chunk;
    if (readyMarker && output.includes(readyMarker)) ready(true);
  });
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk) => { errors += chunk; });
  const done = once(child, "close").then(([code]) => {
    ready(false);
    assert.equal(code, 0, errors);
    return output.trim();
  });
  child.stdin.end("set statement_timeout = '15s';\n" + sql);
  return { started, done };
}

await start(`
  insert into public.revenues (id, description, amount, date)
  values (1801, 'Concorrência de teste', 0.10, current_date);
`).done;

function change(actor, increment, pause = "") {
  return `
    begin;
    set local session authorization authenticator;
    set local role authenticated;
    set local request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000${actor}';
    update public.revenues set amount = amount + ${increment} where id = 1801;
    ${pause}
    commit;
  `;
}

const first = start(change(1, "0.01", "\\echo LOCKED\nselect pg_sleep(2);"), "LOCKED");
try {
  assert.equal(await first.started, true);
  const second = start(change(2, "0.02"));
  await Promise.all([first.done, second.done]);
} catch (error) {
  await first.done.catch(() => {});
  throw error;
}

const ledger = await start(`
  select (old_values->>'amount')::numeric, (new_values->>'amount')::numeric, right(actor_id::text, 1)
  from public.audit_logs where model_type = 'revenues' and model_id = 1801
    and action = 'revenue.update' order by id;
  select amount from public.revenues where id = 1801;
`).done;
assert.equal(ledger.replaceAll("\r\n", "\n"), "0.10|0.11|1\n0.11|0.13|2\n0.13");
console.log("Concorrência: snapshots e autores encadeados corretamente.");
