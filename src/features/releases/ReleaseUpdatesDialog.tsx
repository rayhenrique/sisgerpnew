"use client";

import { useEffect, useRef, useState } from "react";

import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { getSupabaseBrowserClient } from "@/lib/supabase/browser";
import type { ReleaseNoteGroup } from "./catalog";
import { ReleaseNotes } from "./ReleaseNotes";
import { compareSemVer, isStableVersion } from "./semver.mjs";

async function requestUpdates(signal: AbortSignal, versions?: string[]) {
  const supabase = getSupabaseBrowserClient();
  const session = await supabase?.auth.getSession();
  const token = session?.data.session?.access_token;
  if (!token) throw new Error("Sessão indisponível.");

  const response = await fetch("/api/releases", {
    method: versions ? "POST" : "GET",
    headers: {
      Authorization: `Bearer ${token}`,
      ...(versions && { "Content-Type": "application/json" }),
    },
    body: versions ? JSON.stringify({ versions }) : undefined,
    signal,
    cache: "no-store",
  });
  if (!response.ok) throw new Error("Novidades indisponíveis.");
  return response;
}

export function ReleaseUpdatesDialog({ version }: { version: string }) {
  const [releases, setReleases] = useState<ReleaseNoteGroup[]>([]);
  const [saving, setSaving] = useState(false);
  const [failed, setFailed] = useState(false);
  const title = useRef<HTMLHeadingElement>(null);

  useEffect(() => {
    const signal = AbortSignal.timeout(8_000);
    let mounted = true;
    void requestUpdates(signal)
      .then((response) => response.json() as Promise<{ releases: ReleaseNoteGroup[] }>)
      .then(({ releases }) => {
        if (mounted) {
          setReleases(releases.filter((release) => isStableVersion(release.version) &&
            compareSemVer(release.version, version) <= 0));
        }
      })
      .catch(() => {});
    return () => { mounted = false; };
  }, [version]);

  async function confirm() {
    setSaving(true);
    setFailed(false);
    try {
      await requestUpdates(AbortSignal.timeout(8_000), releases.map(({ version }) => version));
      setReleases([]);
    } catch {
      setFailed(true);
    } finally {
      setSaving(false);
    }
  }

  return (
    <Dialog open={releases.length > 0} onOpenChange={(open) => { if (!open) setReleases([]); }}>
      <DialogContent
        className="flex max-h-[85dvh] flex-col"
        onOpenAutoFocus={(event) => {
          event.preventDefault();
          title.current?.focus();
        }}
        onCloseAutoFocus={(event) => {
          event.preventDefault();
          document.getElementById("main-content")?.focus();
        }}
      >
        <DialogHeader className="mb-0 pr-6">
          <DialogTitle ref={title} tabIndex={-1}>Novidades do sistema</DialogTitle>
          <DialogDescription>Veja o que mudou no SISGERP desde a sua última confirmação.</DialogDescription>
        </DialogHeader>
        <div className="min-h-0 overflow-y-auto">
          <ReleaseNotes releases={releases} />
        </div>
        {failed && (
          <p role="alert" className="text-sm text-[color:var(--sis-danger)]">
            Não foi possível salvar sua confirmação. Você pode tentar novamente ou fechar esta janela.
          </p>
        )}
        <DialogFooter className="mt-0">
          <Button type="button" onClick={confirm} disabled={saving}>
            {saving ? "Salvando…" : "Entendi, continuar"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
