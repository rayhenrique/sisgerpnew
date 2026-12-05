export function isPainelGestorEnabled(): boolean {
  return process.env.ENABLE_PAINEL_GESTOR === "true";
}

export function isBackupModuleEnabled(): boolean {
  return process.env.ENABLE_BACKUP_MODULE === "true";
}

export function isActionPlansEnabled(): boolean {
  return process.env.ENABLE_ACTION_PLANS === "true";
}
