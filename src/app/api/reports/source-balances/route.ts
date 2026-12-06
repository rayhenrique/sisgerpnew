import { NextResponse } from "next/server";

import type { SourceBalanceOptions, SourceBalanceReport } from "@/features/reports/sourceBalances/model";
import { sourceBalanceQuery } from "@/features/reports/sourceBalances/query";
import { isActionPlansEnabled } from "@/lib/featureFlags.server";
import { getSupabaseServerClientWithAuth } from "@/lib/supabase/server";
import { getActorFromRequest } from "@/server/admin/usersService";
import { renderReportRows } from "@/server/reports/renderRows";
import { sourceBalanceExportRows } from "@/server/reports/sourceBalanceExport";

const headers = { "Cache-Control": "private, no-store" };
function json(body: object, status = 200) {
  return NextResponse.json(body, { status, headers });
}

export async function GET(request: Request) {
  try {
    const actor = await getActorFromRequest(request);
    if (!actor) return json({ message: "Sessão inválida." }, 401);
    if (!actor.active) return json({ message: "Conta desativada." }, 403);
    const token = request.headers.get("authorization")?.match(/^Bearer\s+(\S+)$/i)?.[1];
    const db = token ? getSupabaseServerClientWithAuth(token) : null;
    if (!db) return json({ message: "Serviço indisponível." }, 503);

    const allowPlans = isActionPlansEnabled();
    const params = new URL(request.url).searchParams;
    const getOptions = () => db.rpc("source_balance_options", { allow_plans: allowPlans });
    if (params.get("view") === "options") {
      const { data, error } = await getOptions();
      if (error || !data) return json({ message: "Não foi possível carregar os filtros do relatório." }, 503);
      return json(data as SourceBalanceOptions);
    }

    const parsed = sourceBalanceQuery.safeParse(Object.fromEntries(params));
    if (!parsed.success || (parsed.data.plan && !allowPlans)) return json({ message: "Filtros inválidos." }, 400);
    const query = parsed.data;
    const { data, error } = await db.rpc("source_balance_report", {
      start_on: query.start, end_on: query.end,
      source_filter: query.source, category_filter: query.category || null,
      classification_filter: query.classification || null, plan_filter: query.plan || null,
      negative_only: query.negative, include_previous: query.previous, allow_plans: allowPlans,
      selected_source: query.detail ?? null, page_number: query.page,
    });
    if (error) return json({ message: "Não foi possível consultar os saldos por fonte." }, 503);
    if (!data) return json({ message: "Consulta indisponível para esta conta." }, 403);
    const report = data as SourceBalanceReport;
    if (!query.format) return json(report);

    const options = await getOptions();
    if (options.error || !options.data) return json({ message: "Não foi possível carregar os nomes dos filtros." }, 503);
    const bytes = await renderReportRows(
      sourceBalanceExportRows(report, query, options.data as SourceBalanceOptions, query.detail),
      "Saldos por Fonte",
      query.format,
    );
    return new Response(new Uint8Array(bytes).buffer, {
      headers: {
        ...headers,
        "Content-Type": query.format === "pdf" ? "application/pdf" : "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "Content-Disposition": 'attachment; filename="saldos-por-fonte.' + query.format + '"',
      },
    });
  } catch {
    return json({ message: "Não foi possível gerar o relatório." }, 500);
  }
}
