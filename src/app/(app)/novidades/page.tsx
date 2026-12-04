import { deployedReleases } from "@/features/releases/catalog";
import { ReleaseNotes } from "@/features/releases/ReleaseNotes";
import { PageShell } from "@/components/app/PageShell";

export default function ReleaseHistoryPage() {
  return (
    <PageShell title="Novidades do sistema" subtitle={null}>
      {deployedReleases.length > 0 ? (
        <ReleaseNotes releases={deployedReleases} />
      ) : (
        <p className="text-sm text-slate-600">Ainda não há novidades publicadas.</p>
      )}
    </PageShell>
  );
}
