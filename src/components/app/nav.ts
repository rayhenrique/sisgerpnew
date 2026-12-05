import type { LucideIcon } from "lucide-react";
import {
  BarChart3,
  BookOpen,
  Database,
  FileText,
  Home,
  Settings,
  Sparkles,
  Tag,
  TrendingDown,
  TrendingUp,
  Users,
  ShieldCheck,
  ClipboardList,
} from "lucide-react";

export type NavItem = {
  label: string;
  href: string;
  Icon: LucideIcon;
  tone?: "default" | "success" | "danger";
};

const allPrimaryNav: NavItem[] = [
  { label: "Dashboard", href: "/dashboard", Icon: Home },
  { label: "Painel Gestor", href: "/painel-gestor", Icon: BarChart3 },
  { label: "Categorias", href: "/categorias", Icon: Tag },
  {
    label: "Classificação de Despesas",
    href: "/classificacao-despesas",
    Icon: FileText,
  },
  { label: "Receitas", href: "/receitas", Icon: TrendingUp, tone: "success" },
  { label: "Despesas", href: "/despesas", Icon: TrendingDown, tone: "danger" },
  { label: "Relatórios", href: "/relatorios", Icon: BarChart3 },
  { label: "Configurações", href: "/configuracoes", Icon: Settings },
  { label: "Manual do Usuário", href: "/manual", Icon: BookOpen },
  { label: "Novidades do sistema", href: "/novidades", Icon: Sparkles },
];

const allAdminNav: NavItem[] = [
  { label: "Usuários", href: "/admin/usuarios", Icon: Users },
  { label: "Auditoria", href: "/admin/auditoria", Icon: ShieldCheck },
  { label: "Backups", href: "/backup", Icon: Database },
];

export const primaryNav = allPrimaryNav.filter((item) => item.href !== "/painel-gestor");

export function getPrimaryNav(painelGestorEnabled = false, actionPlansEnabled = false) {
  const items = painelGestorEnabled ? allPrimaryNav : primaryNav;
  if (!actionPlansEnabled) return items;
  const beforeReports = items.findIndex(({ href }) => href === "/relatorios");
  return [...items.slice(0, beforeReports), { label: "Plano de Ação", href: "/plano-de-acao", Icon: ClipboardList },
    ...items.slice(beforeReports)];
}

export const adminNav = allAdminNav.filter((item) => item.href !== "/backup");

export function getAdminNav(backupModuleEnabled = false) {
  return backupModuleEnabled ? allAdminNav : adminNav;
}

export function getPageTitle(
  pathname: string,
  painelGestorEnabled = false,
  backupModuleEnabled = false,
  actionPlansEnabled = false,
) {
  const all = [...getPrimaryNav(painelGestorEnabled, actionPlansEnabled), ...getAdminNav(backupModuleEnabled)];

  const direct = all.find((i) => i.href === pathname);
  if (direct) return direct.label;

  const prefixMatch = all
    .filter((i) => i.href !== "/dashboard")
    .find((i) => pathname.startsWith(i.href + "/"));
  if (prefixMatch) return prefixMatch.label;

  if (pathname === "/" || pathname === "/dashboard") return "";
  if (pathname === "/minha-conta" || pathname.startsWith("/minha-conta/")) return "Minha Conta";
  if (pathname.startsWith("/admin")) return "Administração";

  return "SISGERP";
}

