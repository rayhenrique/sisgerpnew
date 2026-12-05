export function isPainelGestorEnabled(): boolean {
  return process.env.ENABLE_PAINEL_GESTOR === "true";
}
