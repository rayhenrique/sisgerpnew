"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useId, useState, type FormEvent } from "react";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { PageShell } from "@/components/app/PageShell";
import { actionPlanRequest, downloadActionPlan } from "./api";
import { actionPlanStatuses, formatPlanMoney as money, type ActionPlan, type EntryKind, type PlanDetails, type PlanEntry, type PlanEvent, type PlanInput } from "./model";

const href = "/plano-de-acao";
const pageSize = 25;
const selectClass = "h-10 rounded-md border bg-background px-3 text-sm";
const panelClass = "space-y-4";
const initial: PlanInput = {
  code: "", name: "", description: "", objective: "", department: "", start_date: "", end_date: "",
  goal: null, notes: "", status: "planejado",
};
const eventLabels = { INSERT: "Incluído", UPDATE: "Alterado", DELETE: "Excluído" };

function useData<T>(params: Record<string, string> | null, refresh: number) {
  const key = params === null ? null : new URLSearchParams(params).toString();
  const [result, setResult] = useState<{ key: string; refresh: number; data?: T; error?: string }>();
  useEffect(() => {
    if (key === null) return;
    const abort = new AbortController();
    actionPlanRequest<T>(Object.fromEntries(new URLSearchParams(key)), undefined, abort.signal)
      .then((data) => setResult({ key, refresh, data }))
      .catch((error) => {
        if (!abort.signal.aborted) setResult({ key, refresh, error: error.message });
      });
    return () => abort.abort();
  }, [key, refresh]);
  return result?.key === key && result.refresh === refresh ? result : undefined;
}

function Feedback({ error, pending }: { error?: string; pending?: boolean }) {
  if (error) return <p role="alert" className="rounded-md bg-red-50 p-3 text-sm text-red-800">{error}</p>;
  if (pending) return <p role="status" className="text-sm text-slate-600">Carregando…</p>;
  return null;
}

function Pages({ page, total, setPage }: { page: number; total: number; setPage: (page: number) => void }) {
  if (total <= pageSize && page === 1) return null;
  return <nav aria-label="Paginação" className="flex flex-wrap items-center gap-3 print:hidden">
    <Button variant="secondary" size="sm" disabled={page === 1} onClick={() => setPage(page - 1)}>Anterior</Button>
    <span className="text-sm">Página {page} de {Math.max(1, Math.ceil(total / pageSize))}</span>
    <Button variant="secondary" size="sm" disabled={page * pageSize >= total} onClick={() => setPage(page + 1)}>Próxima</Button>
  </nav>;
}

function PlanEditor({ plan, close, saved }: { plan: ActionPlan | null; close: () => void; saved: (id: string) => void }) {
  const id = useId();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const value = plan ?? initial;

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const items = Object.fromEntries(new FormData(event.currentTarget));
    setBusy(true);
    setError("");
    try {
      const goal = String(items.goal).trim().replace(",", ".");
      const result = await actionPlanRequest<{ id: string }>({ view: "save" }, {
        id: plan?.id,
        plan: { ...items, goal: goal || null },
      });
      saved(result.id);
    } catch (error) {
      setError(error instanceof Error ? error.message : "Erro ao salvar.");
    } finally {
      setBusy(false);
    }
  }

  const fields = [
    ["code", "Código", 40, "text"], ["name", "Nome", 160, "text"],
    ["department", "Secretaria ou setor", 160, "text"],
    ["start_date", "Início", 10, "date"], ["end_date", "Fim", 10, "date"],
    ["goal", "Meta financeira (opcional)", 16, "text"],
  ] as const;

  return <Dialog open onOpenChange={(open) => { if (!open && !busy) close(); }}>
    <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-xl">
      <DialogHeader><DialogTitle>{plan ? "Editar plano" : "Novo plano"}</DialogTitle>
        <DialogDescription>Informe os dados de acompanhamento do plano.</DialogDescription></DialogHeader>
      <form onSubmit={submit} className="space-y-4">
        <div className="grid gap-3 sm:grid-cols-2">
          {fields.map(([key, title, max, type]) => <label key={key} className="space-y-1 text-sm" htmlFor={id + key}>
            <span>{title}</span>
            <Input id={id + key} name={key} type={type} required={key !== "goal"} maxLength={max}
              inputMode={key === "goal" ? "decimal" : undefined} defaultValue={value[key] ?? ""} />
          </label>)}
        </div>
        <label className="grid gap-1 text-sm" htmlFor={id + "status"}>Situação
          <select id={id + "status"} name="status" className={selectClass} defaultValue={value.status}>
            {Object.entries(actionPlanStatuses).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
          </select>
        </label>
        {([["description", "Descrição"], ["objective", "Objetivo"], ["notes", "Observações"]] as const).map(([key, label]) =>
          <label key={key} htmlFor={id + key} className="grid gap-1 text-sm">{label}
            <textarea id={id + key} name={key} rows={2} maxLength={4000} defaultValue={value[key]}
              className="rounded-md border bg-background p-2" />
          </label>)}
        <Feedback error={error} />
        <div className="flex justify-end gap-2">
          <Button type="button" variant="secondary" disabled={busy} onClick={close}>Cancelar</Button>
          <Button disabled={busy}>Salvar</Button>
        </div>
      </form>
    </DialogContent>
  </Dialog>;
}

export function ActionPlansList() {
  const router = useRouter();
  const [q, setQ] = useState("");
  const [status, setStatus] = useState("");
  const [page, setPage] = useState(1);
  const [editor, setEditor] = useState(false);
  const result = useData<{ items: ActionPlan[]; total: number; canManage: boolean }>({
    q, page: String(page), ...(status ? { status } : {}),
  }, 0);
  return <PageShell title="Plano de Ação" subtitle="Acompanhe metas e lançamentos vinculados.">
    <div className={panelClass}>
      <div className="flex flex-wrap gap-3">
        <Input type="search" aria-label="Buscar por código, nome ou setor" placeholder="Buscar por código, nome ou setor"
          value={q} onChange={(event) => { setQ(event.target.value); setPage(1); }} className="sm:max-w-sm" />
        <select aria-label="Filtrar por situação" className={selectClass} value={status}
          onChange={(event) => { setStatus(event.target.value); setPage(1); }}>
          <option value="">Todas as situações</option>
          {Object.entries(actionPlanStatuses).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
        </select>
        {result?.data?.canManage && <Button onClick={() => setEditor(true)}>Novo plano</Button>}
      </div>
      <Feedback error={result?.error} pending={!result} />
      {result?.data?.items.length === 0 && <p>Nenhum plano encontrado.</p>}
      <div className="grid gap-4 lg:grid-cols-2">
        {result?.data?.items.map((plan) => <Card key={plan.id}>
          <CardHeader>
            <CardTitle><Link className="underline underline-offset-4" href={href + "/" + plan.id}>{plan.code} — {plan.name}</Link></CardTitle>
            <p className="text-sm text-slate-600">{plan.department} · {actionPlanStatuses[plan.status]}</p>
          </CardHeader>
          <CardContent><Metrics plan={plan} /></CardContent>
        </Card>)}
      </div>
      {result?.data && <Pages page={page} total={result.data.total} setPage={setPage} />}
    </div>
    {editor && <PlanEditor plan={null} close={() => setEditor(false)} saved={(id) => router.push(href + "/" + id)} />}
  </PageShell>;
}

function Metrics({ plan, detailed = false }: { plan: ActionPlan; detailed?: boolean }) {
  const percent = (input: string | null) => input === null ? "—" : input.replace(".", ",") + "%";
  const metrics = [["Meta financeira", money(plan.goal)], ["Receitas", money(plan.income)],
    ["Despesas", money(plan.spent)], ["Saldo gerencial", money(plan.balance)]];
  if (detailed) metrics.push(["Falta captar", money(plan.remaining)], ["Captação", percent(plan.funding_percent)],
    ["Consumo dos recursos", percent(plan.consumption_percent)]);
  return <dl className="grid grid-cols-2 gap-3 sm:grid-cols-4">
    {metrics.map(([label, value]) => <div key={label} className="rounded-md border p-3">
      <dt className="text-xs text-slate-600">{label}</dt><dd className="break-words font-semibold">{value}</dd>
    </div>)}
  </dl>;
}

function Breakdown({ title, items }: { title: string; items: PlanDetails["categories"] }) {
  const max = items.reduce((top, item) => Math.max(top, Math.abs(Number(item.amount))), 1);
  return <Card><CardHeader><CardTitle>{title}</CardTitle></CardHeader><CardContent>
    {items.length === 0 && <p className="text-sm text-slate-600">Sem despesas vinculadas.</p>}
    <ul className="space-y-3">{items.map((item) => <li key={item.id ?? "none"}>
      <div className="flex justify-between gap-3 text-sm"><span>{item.name}</span><span>{money(item.amount)}</span></div>
      <div aria-hidden className="mt-1 h-2 rounded bg-slate-100"><div className="h-full rounded bg-emerald-700"
        style={{ width: Math.abs(Number(item.amount)) / max * 100 + "%" }} /></div>
    </li>)}</ul>
  </CardContent></Card>;
}

function Overview({ plan }: { plan: PlanDetails }) {
  const max = plan.monthly.reduce((top, item) => Math.max(top, Math.abs(Number(item.income)), Math.abs(Number(item.spent))), 1);
  return <div className="space-y-4">
    {Number(plan.balance) < 0 && <p role="status" className="rounded-md bg-amber-50 p-3 text-amber-900">O plano está com saldo gerencial negativo.</p>}
    <Metrics plan={plan} detailed />
    <Card><CardHeader><CardTitle>Evolução mensal</CardTitle></CardHeader><CardContent>
      {!plan.monthly.length && <p className="text-sm text-slate-600">Sem lançamentos vinculados.</p>}
      <ul className="space-y-3">{plan.monthly.map((month) => <li key={month.month} className="grid gap-2 sm:grid-cols-[6rem_1fr_1fr]">
        <span className="font-medium">{month.month}</span>
        {(["income", "spent"] as const).map((field) => <div key={field} className="text-sm">
          <span>{field === "income" ? "Receitas" : "Despesas"} {money(month[field])}</span>
          <div aria-hidden className="mt-1 h-2 rounded bg-slate-100"><div className={field === "income" ? "h-full rounded bg-green-700" : "h-full rounded bg-rose-700"}
            style={{ width: Math.abs(Number(month[field])) / max * 100 + "%" }} /></div>
        </div>)}
      </li>)}</ul>
    </CardContent></Card>
    <div className="grid gap-4 lg:grid-cols-2">
      <Breakdown title="Despesas por categoria" items={plan.categories} />
      <Breakdown title="Despesas por classificação" items={plan.classifications} />
    </div>
  </div>;
}

function Entries({ plan, kind, refresh, changed }: { plan: string; kind: EntryKind; refresh: number; changed: () => void }) {
  const [page, setPage] = useState(1);
  const [availablePage, setAvailablePage] = useState(1);
  const [q, setQ] = useState("");
  const [picker, setPicker] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const data = useData<{ items: PlanEntry[]; total: number }>({ view: "entries", plan, kind, page: String(page) }, refresh);
  const options = useData<{ items: PlanEntry[]; total: number }>(
    picker ? { view: "available", kind, q, page: String(availablePage) } : null, refresh,
  );

  async function link(entry: string, view: "link" | "unlink") {
    setError("");
    setBusy(true);
    try {
      await actionPlanRequest({ view }, { plan, kind, entry: String(entry) });
      if (view === "link") { setPicker(false); setPage(1); }
      if (view === "unlink" && data?.data?.items.length === 1) setPage(Math.max(1, page - 1));
      changed();
    } catch (error) {
      setError(error instanceof Error ? error.message : "Operação não concluída.");
    } finally { setBusy(false); }
  }

  return <div className={panelClass}>
    <Button variant="secondary" onClick={() => { setPicker(!picker); setError(""); }}>{picker ? "Fechar busca" : "Vincular lançamento"}</Button>
    <Feedback error={error} />
    {picker && <Card><CardContent className="space-y-3 pt-4">
      <Input type="search" aria-label="Buscar lançamento" placeholder="Buscar descrição" value={q}
        onChange={(event) => { setQ(event.target.value); setAvailablePage(1); }} />
      <Feedback error={options?.error} pending={!options} />
      {!options?.data?.total && options?.data && <p>Nenhum lançamento encontrado.</p>}
      {options?.data?.items.map((entry) => <div key={entry.id} className="flex flex-wrap items-center justify-between gap-2 border-b py-2 text-sm">
        <span>{entry.date} · {entry.description} · {money(entry.amount)}</span>
        <Button size="sm" disabled={busy || Boolean(entry.attached_plan)} onClick={() => void link(entry.id, "link")}>
          {entry.attached_plan ? "Já vinculado" : "Vincular"}
        </Button>
      </div>)}
      {options?.data && <Pages page={availablePage} total={options.data.total} setPage={setAvailablePage} />}
    </CardContent></Card>}
    <Feedback error={data?.error} pending={!data} />
    {data?.data?.items.length === 0 && <p>Nenhum lançamento vinculado.</p>}
    <ul className="divide-y">{data?.data?.items.map((entry) => <li key={entry.id} className="flex flex-wrap items-center justify-between gap-2 py-3">
      <span>{entry.date} · {entry.description} · {money(entry.amount)}</span>
      <Button variant="secondary" size="sm" disabled={busy} onClick={() => void link(entry.entry_id ?? entry.id, "unlink")}>Desvincular</Button>
    </li>)}</ul>
    {data?.data && <Pages page={page} total={data.data.total} setPage={setPage} />}
  </div>;
}

function History({ plan, refresh }: { plan: string; refresh: number }) {
  const [page, setPage] = useState(1);
  const data = useData<{ items: PlanEvent[]; total: number }>(
    { view: "history", plan, page: String(page) }, refresh,
  );
  return <div className={panelClass}>
    <Feedback error={data?.error} pending={!data} />
    {data?.data?.items.length === 0 && <p>Sem registros neste plano.</p>}
    <ol className="divide-y">{data?.data?.items.map((event) => <li key={event.id} className="space-y-1 py-3">
      <p className="font-medium">{event.resource === "plan" ? "Plano" : "Vínculo"} · {eventLabels[event.operation]}</p>
      <p className="text-sm text-slate-600">{new Date(event.recorded_at).toLocaleString("pt-BR")} · {event.actor_id ?? event.db_role}</p>
      <details className="text-sm"><summary>Dados da alteração</summary>
        <pre className="overflow-x-auto whitespace-pre-wrap break-all rounded bg-slate-100 p-2">
          {JSON.stringify({ antes: event.old_values, depois: event.new_values }, null, 2)}
        </pre>
      </details>
    </li>)}</ol>
    {data?.data && <Pages page={page} total={data.data.total} setPage={setPage} />}
  </div>;
}

const tabs = ["Visão geral", "Receitas", "Despesas", "Histórico"] as const;
export function ActionPlanDetail({ id }: { id: string }) {
  const router = useRouter();
  const tabId = useId();
  const [tab, setTab] = useState(0);
  const [refresh, setRefresh] = useState(0);
  const [editing, setEditing] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const result = useData<{ plan: PlanDetails; canManage: boolean }>({ view: "details", plan: id }, refresh);
  const plan = result?.data?.plan;

  async function run(job: () => Promise<unknown>) {
    setBusy(true);
    setError("");
    try { await job(); }
    catch (error) { setError(error instanceof Error ? error.message : "Operação não concluída."); }
    finally { setBusy(false); }
  }

  return <PageShell title={plan ? plan.code + " — " + plan.name : "Plano de Ação"}
    subtitle={plan ? plan.department + " · " + actionPlanStatuses[plan.status] : null}>
    <div className={panelClass}>
      <Link href={href} className="text-sm underline print:hidden">Voltar aos planos</Link>
      <Feedback error={result?.error || error} pending={!result} />
      {result?.error === "Plano não encontrado." && <details><summary>Consultar histórico</summary><History plan={id} refresh={refresh} /></details>}
      {plan && <div data-action-plan-print className={panelClass}>
        <style>{`@media print {
          body:has([data-action-plan-print]) aside, body:has([data-action-plan-print]) header { display: none !important; }
          body:has([data-action-plan-print]) div:has(> #main-content) { padding-left: 0 !important; }
          body:has([data-action-plan-print]) #main-content { padding: 0 !important; }
        }`}</style>
        <p>{plan.start_date} a {plan.end_date}</p>
        {plan.description && <p className="whitespace-pre-wrap">{plan.description}</p>}
        {plan.objective && <p className="whitespace-pre-wrap"><strong>Objetivo</strong> {plan.objective}</p>}
        {plan.notes && <p className="whitespace-pre-wrap"><strong>Observações</strong> {plan.notes}</p>}
        <div className="flex flex-wrap gap-2 print:hidden">
          {result.data?.canManage && <>
            <Button variant="secondary" onClick={() => setEditing(true)}>Editar</Button>
            <Button variant="secondary" onClick={() => setDeleting(true)}>Excluir plano</Button>
          </>}
          <Button variant="secondary" onClick={() => { setTab(0); requestAnimationFrame(() => window.print()); }}>Imprimir visão geral</Button>
          <Button variant="secondary" disabled={busy} onClick={() => void run(() => downloadActionPlan(id, "pdf"))}>PDF</Button>
          <Button variant="secondary" disabled={busy} onClick={() => void run(() => downloadActionPlan(id, "xlsx"))}>Excel</Button>
        </div>
        <div role="tablist" aria-label="Detalhes do plano" className="flex flex-wrap gap-1 border-b print:hidden"
          onKeyDown={(event) => {
            if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
            event.preventDefault();
            const next = event.key === "Home" ? 0 : event.key === "End" ? tabs.length - 1
              : (tab + (event.key === "ArrowLeft" ? -1 : 1) + tabs.length) % tabs.length;
            setTab(next);
            document.getElementById(tabId + next)?.focus();
          }}>
          {tabs.map((label, i) => <button key={label} id={tabId + i} type="button" role="tab" tabIndex={i === tab ? 0 : -1}
            aria-selected={i === tab} aria-controls={tabId + "panel"} onClick={() => setTab(i)}
            className={i === tab ? "border-b-2 border-foreground px-3 py-2 font-semibold" : "px-3 py-2"}>{label}</button>)}
        </div>
        <div role="tabpanel" id={tabId + "panel"} aria-labelledby={tabId + tab} tabIndex={0}>
          {tab === 0 && <Overview plan={plan} />}
          {tab === 1 && <Entries key="revenues" plan={id} kind="revenues" refresh={refresh} changed={() => setRefresh(refresh + 1)} />}
          {tab === 2 && <Entries key="expenses" plan={id} kind="expenses" refresh={refresh} changed={() => setRefresh(refresh + 1)} />}
          {tab === 3 && <History plan={id} refresh={refresh} />}
        </div>
        {editing && <PlanEditor plan={plan} close={() => setEditing(false)} saved={() => { setEditing(false); setRefresh(refresh + 1); }} />}
        <Dialog open={deleting} onOpenChange={setDeleting}><DialogContent>
          <DialogHeader><DialogTitle>Excluir plano?</DialogTitle>
            <DialogDescription>Os vínculos serão removidos. As receitas e despesas permanecem no sistema.</DialogDescription></DialogHeader>
          <Feedback error={error} />
          <div className="flex justify-end gap-2">
            <Button variant="secondary" onClick={() => setDeleting(false)}>Cancelar</Button>
            <Button variant="destructive" disabled={busy} onClick={() => void run(async () => {
              await actionPlanRequest({ view: "delete" }, { id });
              router.push(href);
            })}>Excluir plano</Button>
          </div>
        </DialogContent></Dialog>
      </div>}
    </div>
  </PageShell>;
}
