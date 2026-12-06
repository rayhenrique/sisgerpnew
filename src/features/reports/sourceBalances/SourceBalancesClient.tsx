"use client";

import Link from "next/link";
import { useEffect, useState, type FormEvent } from "react";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { formatPlanMoney } from "@/features/actionPlans/model";
import { guessRangePreset } from "@/features/reports/utils";
import { getSupabaseBrowserClient } from "@/lib/supabase/browser";
import {
  balanceColumns, filterLabels, formatPercent, sourceBalancePageSize, sourceBalanceScope,
  type Balance, type SourceBalanceFilters, type SourceBalanceOptions, type SourceBalanceReport,
} from "./model";

const columnsStyle = "px-3 py-2 text-right whitespace-nowrap";
const selectStyle = "h-10 rounded-md border border-input bg-background px-3 text-sm";
const emptyOptions: SourceBalanceOptions = { categories: [], classifications: [], plans: [] };
const categoryTypes = [["bloco", "Blocos"], ["grupo", "Grupos"], ["acao", "Ações"]] as const;

async function request(params: URLSearchParams, signal?: AbortSignal) {
  const db = getSupabaseBrowserClient();
  if (!db) throw new Error("Serviço indisponível.");
  const { data } = await db.auth.getSession();
  if (!data.session) throw new Error("Sessão expirada. Entre novamente.");
  const response = await fetch("/api/reports/source-balances?" + params, {
    headers: { Authorization: "Bearer " + data.session.access_token },
    cache: "no-store",
    signal,
  });
  if (!response.ok) {
    const body = await response.json().catch(() => null);
    throw new Error(body?.message ?? "Não foi possível carregar o relatório.");
  }
  return response;
}

function query(filters: SourceBalanceFilters, detail?: string, page = 1, format?: "pdf" | "xlsx") {
  const params = new URLSearchParams(Object.entries(filters).map(([key, value]) => [key, String(value)]));
  if (detail) params.set("detail", detail);
  params.set("page", String(page));
  if (format) params.set("format", format);
  return params;
}

function BalanceCells({ columns, row }: { columns: ReturnType<typeof balanceColumns>; row: Balance }) {
  return columns.map(({ key }) => (
    <td className={columnsStyle + (key === "final" && row.final.startsWith("-") ? " font-bold text-rose-700" : "")} key={key}>
      {key === "consumption" ? formatPercent(row[key]) : formatPlanMoney(row[key])}
    </td>
  ));
}

export function SourceBalancesClient({ actionPlansEnabled }: { actionPlansEnabled: boolean }) {
  const [filters, setFilters] = useState<SourceBalanceFilters>(() => {
    const { start, end } = guessRangePreset("month");
    return { start, end, source: "all", category: "", classification: "", plan: "", negative: false, previous: true };
  });
  const [options, setOptions] = useState(emptyOptions);
  const [optionsError, setOptionsError] = useState("");
  const [result, setResult] = useState<{ filters: SourceBalanceFilters; report: SourceBalanceReport; detail?: string; page: number }>();
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const controller = new AbortController();
    request(new URLSearchParams({ view: "options" }), controller.signal)
      .then((response) => response.json()).then((data) => {
        if (!controller.signal.aborted) setOptions(data);
      })
      .catch(() => {
        if (!controller.signal.aborted) setOptionsError("Não foi possível carregar as opções de filtro. Recarregue a página para tentar novamente.");
      });
    return () => controller.abort();
  }, []);

  async function load(applied: SourceBalanceFilters, detail?: string, page = 1) {
    setBusy(true);
    setError("");
    try {
      const response = await request(query(applied, detail, page));
      const report: SourceBalanceReport = await response.json();
      setResult({ filters: applied, report, detail, page });
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Falha na consulta.");
    } finally {
      setBusy(false);
    }
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    void load(filters);
  }

  async function download(format: "pdf" | "xlsx") {
    if (!result) return;
    setBusy(true);
    setError("");
    try {
      const response = await request(query(result.filters, result.detail, 1, format));
      const href = URL.createObjectURL(await response.blob());
      const link = document.createElement("a");
      link.href = href;
      link.download = "saldos-por-fonte." + format;
      link.click();
      window.setTimeout(() => URL.revokeObjectURL(href), 1000);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Falha na exportação.");
    } finally {
      setBusy(false);
    }
  }

  function update<K extends keyof SourceBalanceFilters>(key: K, value: SourceBalanceFilters[K]) {
    setFilters((current) => ({ ...current, [key]: value }));
  }

  const columns = balanceColumns(result?.filters.previous ?? true);
  const detail = result?.report.detail;
  const detailName = result?.report.rows.find((row) => row.key === result?.detail)?.name;

  return (
    <section className="space-y-4" data-source-balance-print>
      <style>{`@media print {
        body:has([data-source-balance-print]) { background: white; }
        body:has([data-source-balance-print]) :is(aside, header, nav, [data-source-controls]) { display: none !important; }
        body:has([data-source-balance-print]) #main-content { padding: 0; }
        body:has([data-source-balance-print]) div:has(> #main-content) { padding-left: 0 !important; }
        @page { size: landscape; margin: 12mm; }
        [data-source-balance-print] table { width: 100%; font-size: 10px; }
        [data-source-balance-print] tr { break-inside: avoid; }
        [data-source-balance-print] .overflow-x-auto { overflow: visible; }
      }`}</style>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-lg font-semibold text-slate-900">Saldos por Fonte de Recurso</h1>
        <Link className="text-sm underline" href="/relatorios" data-source-controls>Voltar aos relatórios</Link>
      </div>
      <p className="text-sm text-slate-600">{sourceBalanceScope}</p>
      <Card data-source-controls>
        <CardHeader><CardTitle>Filtros</CardTitle></CardHeader>
        <CardContent>
          <form onSubmit={submit} className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
            <label className="grid gap-1 text-sm">Data inicial
              <Input type="date" required max={filters.end} value={filters.start} onChange={(event) => update("start", event.target.value)} />
            </label>
            <label className="grid gap-1 text-sm">Data final
              <Input type="date" required min={filters.start} value={filters.end} onChange={(event) => update("end", event.target.value)} />
            </label>
            <label className="grid gap-1 text-sm">Fonte
              <select className={selectStyle} value={filters.source} onChange={(event) => update("source", event.target.value)}>
                <option value="all">Todas</option><option value="unassigned">Sem fonte</option>
                {options.categories.filter((item) => item.type === "fonte").map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
              </select>
            </label>
            <label className="grid gap-1 text-sm">Categoria
              <select className={selectStyle} value={filters.category} onChange={(event) => update("category", event.target.value)}>
                <option value="">Todas</option>
                {categoryTypes.map(([type, label]) => <optgroup key={type} label={label}>
                  {options.categories.filter((item) => item.type === type).map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
                </optgroup>)}
              </select>
            </label>
            <label className="grid gap-1 text-sm">Classificação da despesa
              <select className={selectStyle} value={filters.classification} onChange={(event) => update("classification", event.target.value)}>
                <option value="">Todas</option>
                {options.classifications.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
              </select>
            </label>
            {actionPlansEnabled && <label className="grid gap-1 text-sm">Plano de Ação
              <select className={selectStyle} value={filters.plan} onChange={(event) => update("plan", event.target.value)}>
                <option value="">Todos</option>
                {options.plans.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
              </select>
            </label>}
            <div className="flex flex-wrap items-center gap-4 sm:col-span-2">
              <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={filters.previous} onChange={(event) => update("previous", event.target.checked)} /> Incluir saldo anterior</label>
              <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={filters.negative} onChange={(event) => update("negative", event.target.checked)} /> Somente fontes com saldo negativo</label>
            </div>
            <div><Button type="submit" disabled={busy}>Consultar</Button></div>
          </form>
          {optionsError && <p role="status" className="mt-2 text-sm text-rose-700">{optionsError}</p>}
        </CardContent>
      </Card>
      {busy && <p role="status" data-source-controls>Processando…</p>}
      {error && <p role="alert" data-source-controls className="text-sm text-rose-700">{error}</p>}
      {result && <>
        <div className="flex flex-wrap gap-2" data-source-controls>
          <Button variant="secondary" disabled={busy} onClick={() => window.print()}>Imprimir</Button>
          <Button variant="secondary" disabled={busy} onClick={() => void download("pdf")}>PDF</Button>
          <Button variant="secondary" disabled={busy} onClick={() => void download("xlsx")}>Excel</Button>
        </div>
        <dl className="flex flex-wrap gap-x-4 gap-y-1 text-sm">
          {filterLabels(result.filters, options).map(([label, value]) => <div key={label}><dt className="inline font-medium">{label}: </dt><dd className="inline">{value}</dd></div>)}
        </dl>
        {result.report.unassigned > 0 && <p className="rounded-md bg-amber-50 p-3 text-sm text-amber-900">
          Cobertura incompleta. {result.report.unassigned} lançamento(s) do recorte sem fonte identificável.
        </p>}
        {result.report.rows.some((row) => row.final.startsWith("-")) && <p className="rounded-md bg-rose-50 p-3 text-sm text-rose-900">Há fontes com saldo negativo no recorte.</p>}
        <Card>
          <CardHeader><CardTitle>Resumo por fonte</CardTitle></CardHeader>
          <CardContent className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead><tr><th scope="col" className="px-3 py-2 text-left">Fonte</th>{columns.map(({ label }) => <th scope="col" className={columnsStyle} key={label}>{label}</th>)}</tr></thead>
              <tbody>
                {result.report.rows.map((row) => <tr key={row.key} className="border-t">
                  <th scope="row" className="px-3 py-2 text-left">
                    <span className="hidden print:inline">{row.name}</span>
                    <button type="button" className="text-left underline underline-offset-2 print:hidden" aria-pressed={row.key === result.detail} disabled={busy}
                      onClick={() => void load(result.filters, row.key)}>{row.name}</button>
                  </th>
                  <BalanceCells columns={columns} row={row} />
                </tr>)}
                {!result.report.rows.length && <tr><td className="p-3" colSpan={columns.length + 1}>Nenhuma fonte no recorte.</td></tr>}
              </tbody>
              <tfoot><tr className="border-t font-semibold"><th scope="row" className="px-3 py-2 text-left">Total geral</th><BalanceCells columns={columns} row={result.report.totals} /></tr></tfoot>
            </table>
          </CardContent>
        </Card>
        {detail && <Card>
          <CardHeader><CardTitle>{detailName}</CardTitle></CardHeader>
          <CardContent className="space-y-4">
            <div className="grid gap-4 lg:grid-cols-3">
              <div>
                <h3 className="font-semibold">Evolução mensal no período</h3>
                {!detail.monthly.length && <p className="text-sm">Sem movimentos no período.</p>}
                {detail.monthly.length > 0 && <table className="w-full text-sm">
                  <thead><tr><th scope="col" className="text-left">Mês</th><th scope="col" className="text-right">Receitas</th><th scope="col" className="text-right">Despesas</th></tr></thead>
                  <tbody>{detail.monthly.map((row) => <tr key={row.month}>
                    <th scope="row" className="text-left font-normal">{row.month}</th><td className="text-right">{formatPlanMoney(row.income)}</td><td className="text-right">{formatPlanMoney(row.expense)}</td>
                  </tr>)}</tbody>
                </table>}
              </div>
              {([["Despesas por categoria", detail.categories], ["Despesas por classificação", detail.classifications]] as const).map(([label, items]) => <div key={label}>
                <h3 className="font-semibold">{label}</h3>
                {items.length ? <ul className="text-sm">{items.map((item, index) => <li key={index} className="flex justify-between gap-2"><span>{item.name}</span><span className="whitespace-nowrap">{formatPlanMoney(item.amount)}</span></li>)}</ul> : <p className="text-sm">Sem despesas no período.</p>}
              </div>)}
            </div>
            {actionPlansEnabled && <div><h3 className="font-semibold">Planos de Ação relacionados</h3>
              {detail.plans.length ? <ul className="text-sm">{detail.plans.map((item) => <li key={item.id}>{item.name}</li>)}</ul> : <p className="text-sm">Nenhum plano relacionado no recorte.</p>}
            </div>}
            <div className="space-y-2" data-source-controls>
              <h3 className="font-semibold">Lançamentos originais ({detail.count})</h3>
              <div className="overflow-x-auto"><table className="w-full text-sm">
                <thead><tr>{["Data", "Tipo", "Lançamento", "Valor", "Recorte"].map((label) => <th key={label} scope="col" className="p-2 text-left">{label}</th>)}</tr></thead>
                <tbody>{detail.transactions.map((row) => <tr className="border-t" key={row.kind + row.id}>
                  <td className="p-2 whitespace-nowrap">{row.date.split("-").reverse().join("/")}</td><td className="p-2 capitalize">{row.kind}</td>
                  <td className="p-2">{row.description} <span className="text-slate-600">#{row.id}</span></td><td className="p-2 whitespace-nowrap">{formatPlanMoney(row.amount)}</td>
                  <td className="p-2">{row.previous ? "Saldo anterior" : "Período"}</td>
                </tr>)}</tbody>
              </table></div>
              {detail.count > 0 && <div className="flex flex-wrap items-center gap-2">
                <Button variant="secondary" disabled={busy || result.page <= 1} onClick={() => void load(result.filters, result.detail, result.page - 1)}>Anterior</Button>
                <span>Página {result.page} de {Math.ceil(detail.count / sourceBalancePageSize)}</span>
                <Button variant="secondary" disabled={busy || result.page * sourceBalancePageSize >= detail.count} onClick={() => void load(result.filters, result.detail, result.page + 1)}>Próxima</Button>
              </div>}
            </div>
          </CardContent>
        </Card>}
      </>}
    </section>
  );
}
