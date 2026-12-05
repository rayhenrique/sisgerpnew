"use client";

import { getSupabaseBrowserClient } from "@/lib/supabase/browser";
import type { EntryKind } from "./model";

export async function actionPlanRequest<T>(
  params: Record<string, string>,
  body?: unknown,
  signal?: AbortSignal,
): Promise<T> {
  const supabase = getSupabaseBrowserClient();
  const { data } = await supabase?.auth.getSession() ?? {};
  const token = data?.session?.access_token;
  if (!token) throw new Error("Sessão inválida.");
  const response = await fetch("/api/action-plans?" + new URLSearchParams(params), {
    method: body === undefined ? "GET" : "POST",
    headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal,
    cache: "no-store",
  });
  if (!response.ok) {
    const error = await response.json().catch(() => null);
    throw new Error(error?.message ?? "Não foi possível acessar o Plano de Ação.");
  }
  return response.json() as Promise<T>;
}

export function saveEntryWithPlan(
  kind: EntryKind,
  entry: string | null,
  plan: string | null,
  payload: Record<string, unknown>,
) {
  return actionPlanRequest({ view: "entry-save" }, { kind, entry, plan, payload });
}

export async function downloadActionPlan(plan: string, format: "pdf" | "xlsx") {
  const supabase = getSupabaseBrowserClient();
  const { data } = await supabase?.auth.getSession() ?? {};
  const token = data?.session?.access_token;
  if (!token) throw new Error("Sessão inválida.");
  const response = await fetch("/api/action-plans?" + new URLSearchParams({ view: format, plan }), {
    headers: { Authorization: "Bearer " + token },
    cache: "no-store",
  });
  if (!response.ok) throw new Error("Não foi possível gerar o relatório.");
  const url = URL.createObjectURL(await response.blob());
  const link = document.createElement("a");
  link.href = url;
  link.download = "plano-de-acao." + format;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
