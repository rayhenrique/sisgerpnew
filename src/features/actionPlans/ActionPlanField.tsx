"use client";

import { createContext, useContext, useEffect, useId, useState } from "react";
import { Input } from "@/components/ui/input";
import { actionPlanRequest } from "./api";
import type { ActionPlan, EntryKind } from "./model";

const ActionPlansEnabled = createContext(false);
export const ActionPlansProvider = ActionPlansEnabled.Provider;

type Choice = Pick<ActionPlan, "id" | "name" | "code">;

export function ActionPlanField({
  kind, entry, value, onChange,
}: {
  kind: EntryKind;
  entry?: string;
  value: string | null | undefined;
  onChange: (id: string | null) => void;
}) {
  const enabled = useContext(ActionPlansEnabled);
  const id = useId();
  const [linked, setLinked] = useState<Choice | null>();
  const [options, setOptions] = useState<Choice[]>([]);
  const [selected, setSelected] = useState<Choice | null>(null);
  const [query, setQuery] = useState("");
  const [error, setError] = useState("");

  useEffect(() => {
    if (!enabled || !entry) return;
    const abort = new AbortController();
    actionPlanRequest<{ plan: Choice | null }>({ view: "selection", kind, entry }, undefined, abort.signal)
      .then(({ plan }) => setLinked(plan))
      .catch(() => { if (!abort.signal.aborted) setError("Não foi possível consultar o vínculo existente."); });
    return () => abort.abort();
  }, [enabled, entry, kind]);

  useEffect(() => {
    if (!enabled) return;
    const abort = new AbortController();
    const timer = setTimeout(() => {
      actionPlanRequest<{ items: Choice[] }>({ q: query }, undefined, abort.signal)
        .then(({ items }) => setOptions(items))
        .catch(() => { if (!abort.signal.aborted) setError("Não foi possível carregar os planos."); });
    }, 180);
    return () => { clearTimeout(timer); abort.abort(); };
  }, [enabled, query]);

  if (!enabled) return null;
  const choices = [...new Map([linked, selected, ...options].filter((plan): plan is Choice => Boolean(plan))
    .map((plan) => [plan.id, plan])).values()];

  return (
    <div className="space-y-2">
      <label htmlFor={id} className="text-sm font-medium">Plano de Ação (opcional)</label>
      <Input type="search" aria-label="Buscar plano de ação" value={query} onChange={(event) => setQuery(event.target.value)} />
      <select id={id} className="h-10 w-full rounded-md border bg-background px-3 text-sm"
        disabled={Boolean(entry && linked === undefined) || Boolean(error)}
        value={value === undefined ? linked?.id ?? "" : value ?? ""}
        onChange={(event) => {
          setSelected(choices.find((plan) => plan.id === event.target.value) ?? null);
          onChange(event.target.value || null);
        }}>
        <option value="">Sem plano de ação</option>
        {choices.map((plan) => <option key={plan.id} value={plan.id}>{plan.code} — {plan.name}</option>)}
      </select>
      {error && <p role="alert" className="text-sm text-red-700">{error}</p>}
    </div>
  );
}
