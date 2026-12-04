import type { ReleaseNoteGroup } from "./catalog";

const categories = [
  ["funcionalidades", "Funcionalidades"],
  ["melhorias", "Melhorias"],
  ["correções", "Correções"],
] as const;

export function ReleaseNotes({ releases }: { releases: ReleaseNoteGroup[] }) {
  return (
    <div className="space-y-5">
      {releases.map(({ version, notes }) => (
        <section key={version} className="space-y-3 rounded-lg border border-slate-200 bg-white p-4">
          <h2 className="text-sm font-semibold text-slate-900">Versão {version}</h2>
          {categories.map(([category, label]) => {
            const items = notes.filter((note) => note.category === category);
            if (!items.length) return null;
            return (
              <div key={category}>
                <h3 className="text-sm font-medium text-slate-800">{label}</h3>
                <ul className="list-disc space-y-1 pl-5 text-sm text-slate-600">
                  {items.map(({ text }, index) => <li key={index}>{text}</li>)}
                </ul>
              </div>
            );
          })}
        </section>
      ))}
    </div>
  );
}
