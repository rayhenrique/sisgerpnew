export const sourceBalancePageSize = 25;
export const sourceBalanceScope = "Valores gerenciais calculados sobre os lançamentos registrados. Não representam saldo bancário nem disponibilidade orçamentária.";

export type SourceBalanceFilters = {
  start: string;
  end: string;
  source: string;
  category: string;
  classification: string;
  plan: string;
  negative: boolean;
  previous: boolean;
};

type Choice = { id: string; name: string };
export type SourceBalanceOptions = {
  categories: (Choice & { type: "fonte" | "bloco" | "grupo" | "acao" })[];
  classifications: Choice[];
  plans: Choice[];
};
export type Balance = {
  opening: string; income: string; expense: string; result: string; final: string;
  consumption: string | null; count: number;
};
export type SourceBalanceReport = {
  rows: (Balance & { key: string; name: string })[];
  totals: Balance;
  unassigned: number;
  detail: {
    count: number;
    transactions: { id: string; kind: "receita" | "despesa"; date: string; description: string; amount: string; previous: boolean }[];
    monthly: { month: string; income: string; expense: string }[];
    categories: { name: string; amount: string }[];
    classifications: { name: string; amount: string }[];
    plans: Choice[];
  } | null;
};

export const formatPercent = (value: string | null) => value === null ? "—" : value.replace(".", ",") + "%";

export function balanceColumns(previous: boolean): { label: string; key: Exclude<keyof Balance, "count"> }[] {
  return [
    ...(previous ? [{ label: "Saldo anterior", key: "opening" as const }] : []),
    { label: "Receitas do período", key: "income" },
    { label: "Despesas do período", key: "expense" },
    ...(previous ? [{ label: "Resultado do período", key: "result" as const }] : []),
    { label: previous ? "Saldo final gerencial" : "Saldo do período", key: "final" },
    { label: "Consumo", key: "consumption" },
  ];
}

export function filterLabels(filters: SourceBalanceFilters, options: SourceBalanceOptions) {
  const label = (id: string, choices: Choice[]) => choices.find((item) => item.id === id)?.name ?? "Cadastro indisponível";
  return [
    ["Período", filters.start.split("-").reverse().join("/") + " a " + filters.end.split("-").reverse().join("/")],
    ["Fonte", filters.source === "all" ? "Todas" : filters.source === "unassigned" ? "Sem fonte" : label(filters.source, options.categories)],
    ["Categoria", filters.category ? label(filters.category, options.categories) : "Todas"],
    ["Classificação da despesa", filters.classification ? label(filters.classification, options.classifications) : "Todas"],
    ...(filters.plan ? [["Plano de Ação", label(filters.plan, options.plans)]] : []),
    ["Saldo negativo", filters.negative ? "Somente fontes negativas" : "Todos os saldos"],
    ["Saldo anterior", filters.previous ? "Incluído" : "Excluído"],
  ];
}
