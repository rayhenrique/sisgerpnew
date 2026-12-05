import { NextResponse } from "next/server";
import { z } from "zod";

import { isActionPlansEnabled } from "@/lib/featureFlags.server";
import { getSupabaseServerClientWithAuth } from "@/lib/supabase/server";
import { getActorFromRequest } from "@/server/admin/usersService";
import { renderActionPlanReport } from "@/server/actionPlans/report";

const uuid = z.uuid();
const entryId = z.string().regex(/^[1-9][0-9]{0,18}$/);
const kindSchema = z.enum(["revenues", "expenses"]);
const statusSchema = z.enum(["planejado", "em_andamento", "concluido", "suspenso", "cancelado"]);
const plain = z.string().trim();
const date = z.iso.date();
const planSchema = z.strictObject({
  code: plain.min(1).max(40), name: plain.min(2).max(160),
  description: plain.max(4000), objective: plain.max(4000), department: plain.min(2).max(160),
  start_date: date, end_date: date, goal: z.string().regex(/^\d{1,13}(?:\.\d{1,2})?$/).nullable(),
  notes: plain.max(4000), status: statusSchema,
}).refine((plan) => plan.end_date >= plan.start_date);
const payloadSchema = z.strictObject({
  description: plain.min(2),
  amount: z.number().positive(),
  date,
  source_id: entryId, category_id: entryId,
  fonte_id: entryId, bloco_id: entryId, grupo_id: entryId, acao_id: entryId,
  classification_id: entryId.optional(), expense_classification_id: entryId.optional(),
});
const pageSize = 25;
const noStore = { "Cache-Control": "private, no-store" };
function json(body: object, status = 200) {
  return NextResponse.json(body, { status, headers: noStore });
}
function failed(error: { code?: string; message?: string }) {
  if (error.code === "23505") return json({ message: "Código já usado ou lançamento já vinculado a um plano." }, 409);
  if (error.code === "42501") return json({ message: "Operação indisponível ou sem permissão." }, 403);
  if (error.code === "23503" || error.code === "P0002") return json({ message: "Plano ou lançamento indisponível." }, 404);
  if (error.code?.startsWith("22") || error.code === "23514") {
    return json({ message: "Dados inválidos ou lançamento incompatível com as regras atuais." }, 400);
  }
  return json({ message: "Não foi possível concluir a operação." }, 500);
}
async function authorize(request: Request) {
  if (!isActionPlansEnabled()) return json({ message: "Recurso indisponível." }, 404);
  const actor = await getActorFromRequest(request);
  if (!actor) return json({ message: "Sessão inválida." }, 401);
  if (!actor.active) return json({ message: "Conta desativada." }, 403);
  const token = request.headers.get("authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1];
  const db = token ? getSupabaseServerClientWithAuth(token) : null;
  if (!db) return json({ message: "Serviço indisponível." }, 503);
  return { db, canManage: actor.role === "admin" || actor.role === "superadmin" };
}

function parsedPage(value: string | null) {
  return z.coerce.number().int().min(1).max(1000000).parse(value ?? "1");
}

export async function GET(request: Request) {
  try {
    const auth = await authorize(request);
    if (auth instanceof Response) return auth;
    const { db, canManage } = auth;
    const params = new URL(request.url).searchParams;
    const view = params.get("view") ?? "list";
    const page = parsedPage(params.get("page"));
    const offset = (page - 1) * pageSize;
    const entries = "id,entry_id,description,date,amount";
    let search = plain.max(160).parse(params.get("q") ?? "");
    search = search.replace(/[\\%_]/g, "\\$&");

    if (view === "list") {
      let query = db.from("action_plan_overview").select(
        "id,code,name,description,objective,department,start_date,end_date,goal,notes,status,income,spent,balance,remaining,funding_percent,consumption_percent",
        { count: "exact" },
      );
      if (search) query = query.ilike("search_text", "%" + search + "%");
      if (params.has("status")) query = query.eq("status", statusSchema.parse(params.get("status")));
      const { data, count, error } = await query.order("name").order("id").range(offset, offset + pageSize - 1);
      return error ? failed(error) : json({ items: data, total: count ?? 0, canManage });
    }

    if (view === "available" || view === "selection") {
      const kind = kindSchema.parse(params.get("kind"));
      const fk = kind === "revenues" ? "revenue_id" : "expense_id";
      if (view === "selection") {
        const { data, error } = await db.from("action_plan_links").select("plan:action_plans(id,code,name)")
          .eq(fk, entryId.parse(params.get("entry"))).maybeSingle();
        return error ? failed(error) : json({ plan: data?.plan ?? null });
      }
      let query = db.from("action_plan_candidates").select("id,description,date,amount,attached_plan", { count: "exact" }).eq("kind", kind);
      if (search) query = query.ilike("description", "%" + search + "%");
      const { data, count, error } = await query.order("date", { ascending: false }).order("sort_id", { ascending: false })
        .range(offset, offset + pageSize - 1);
      return error ? failed(error) : json({ items: data, total: count ?? 0 });
    }

    const plan = uuid.parse(params.get("plan"));
    if (view === "entries" || view === "history") {
      const result = view === "entries"
        ? await db.from("action_plan_entries").select(entries, { count: "exact" }).eq("plan_id", plan)
          .eq("kind", kindSchema.parse(params.get("kind"))).order("date", { ascending: false })
          .order("id", { ascending: false }).range(offset, offset + pageSize - 1)
        : await db.from("action_plan_history").select("*", { count: "exact" }).eq("plan_id", plan)
          .order("id", { ascending: false }).range(offset, offset + pageSize - 1);
      return result.error ? failed(result.error) : json({ items: result.data, total: result.count ?? 0 });
    }

    if (view === "details" || view === "pdf" || view === "xlsx") {
      const { data, error } = await db.rpc("action_plan_details", { plan });
      if (error) return failed(error);
      if (!data) return json({ message: "Plano não encontrado." }, 404);
      if (view === "details") return json({ plan: data, canManage });
      const bytes = await renderActionPlanReport(data, view);
      return new Response(new Uint8Array(bytes).buffer, {
        headers: {
          ...noStore,
          "Content-Type": view === "pdf" ? "application/pdf" : "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
          "Content-Disposition": 'attachment; filename="plano-de-acao.' + view + '"',
        },
      });
    }
    return json({ message: "Consulta inválida." }, 400);
  } catch (error) {
    return error instanceof z.ZodError ? json({ message: "Consulta inválida." }, 400) : failed({});
  }
}

export async function POST(request: Request) {
  try {
    const auth = await authorize(request);
    if (auth instanceof Response) return auth;
    const { db, canManage } = auth;
    const body = await request.json().catch(() => null);
    const view = new URL(request.url).searchParams.get("view");
    if (view === "save" || view === "delete") {
      if (!canManage) return json({ message: "Edição de planos restrita a administradores." }, 403);
      if (view === "delete") {
        const id = uuid.parse(body?.id);
        const { data, error } = await db.from("action_plans").delete().eq("id", id).select("id").maybeSingle();
        return error ? failed(error) : data ? json({ id }) : json({ message: "Plano não encontrado." }, 404);
      }
      const { id, plan } = z.strictObject({ id: uuid.optional(), plan: planSchema }).parse(body);
      const query = db.from("action_plans");
      const { data, error } = await (id ? query.update(plan).eq("id", id) : query.insert(plan))
        .select("id").maybeSingle();
      return error ? failed(error) : data ? json({ id: data.id }) : json({ message: "Plano não encontrado." }, 404);
    }
    if (view === "link" || view === "unlink") {
      const input = z.strictObject({ plan: uuid, kind: kindSchema, entry: entryId }).parse(body);
      const fk = input.kind === "revenues" ? "revenue_id" : "expense_id";
      const query = db.from("action_plan_links");
      const { error } = await (view === "link"
        ? query.insert({ plan_id: input.plan, [fk]: input.entry })
        : query.delete().eq("plan_id", input.plan).eq(fk, input.entry));
      return error ? failed(error) : json({ ok: true });
    }
    if (view === "entry-save") {
      const input = z.strictObject({ kind: kindSchema, entry: entryId.nullable(), plan: uuid.nullable(), payload: payloadSchema }).parse(body);
      const { error } = await db.rpc("action_plan_save_entry", input);
      return error ? failed(error) : json({ ok: true });
    }
    return json({ message: "Operação inválida." }, 400);
  } catch (error) {
    return error instanceof z.ZodError ? json({ message: "Confira os campos informados." }, 400) : failed({});
  }
}
