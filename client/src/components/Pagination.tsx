interface Props { page: number; totalPages: number; onChange: (p: number) => void; }

export default function Pagination({ page, totalPages, onChange }: Props) {
  if (totalPages <= 1) return null;
  return (
    <div className="flex flex-col items-center justify-between gap-3 pt-4 text-sm text-slate-600 sm:flex-row">
      <p>Page {page} sur {totalPages}</p>
      <div className="flex w-full gap-2 sm:w-auto">
        <button onClick={() => onChange(Math.max(1, page - 1))} disabled={page <= 1} className="btn-secondary flex-1 sm:flex-none">Précédent</button>
        <button onClick={() => onChange(Math.min(totalPages, page + 1))} disabled={page >= totalPages} className="btn-secondary flex-1 sm:flex-none">Suivant</button>
      </div>
    </div>
  );
}
