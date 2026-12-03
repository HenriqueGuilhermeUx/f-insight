import { useState } from 'react';
import { Link } from 'react-router-dom';
import { ShieldCheck, X } from 'lucide-react';

const STORAGE_KEY = 'finsight-announcement-compliance-v1';

function wasDismissed() {
  try {
    return localStorage.getItem(STORAGE_KEY) === '1';
  } catch {
    return false;
  }
}

/** Aviso dentro do app sobre a Central de Compliance (pode ser dispensado). */
export default function ComplianceAnnouncement({ isAdmin }: { isAdmin: boolean }) {
  const [hidden, setHidden] = useState(wasDismissed);
  if (hidden) return null;

  function dismiss() {
    try {
      localStorage.setItem(STORAGE_KEY, '1');
    } catch {
      // Sem armazenamento local: o aviso só some nesta sessão.
    }
    setHidden(true);
  }

  return (
    <div className="mb-6 flex flex-col gap-3 rounded-2xl border border-emerald-500/30 bg-emerald-500/10 p-4 sm:flex-row sm:items-center sm:justify-between">
      <div className="flex gap-3">
        <ShieldCheck className="mt-0.5 h-5 w-5 shrink-0 text-emerald-300" />
        <div>
          <p className="font-bold text-white">Novo: histórico auditável e Central de Compliance</p>
          <p className="text-sm text-slate-300">
            Mensagens com selo de integridade, ciência do cliente, sinalização de linguagem de risco e exportação do histórico
            para o diretor responsável. Pensado para quem atende por mais de uma corretora.
          </p>
        </div>
      </div>
      <div className="flex shrink-0 items-center gap-2">
        <Link
          to={isAdmin ? '/admin/compliance' : '/admin/contato'}
          className="rounded-xl bg-emerald-400 px-4 py-2 text-sm font-black text-slate-950 hover:bg-emerald-300"
        >
          {isAdmin ? 'Abrir Central' : 'Ver comunicação'}
        </Link>
        <button onClick={dismiss} aria-label="Dispensar aviso" className="rounded-lg p-2 text-slate-400 hover:text-white">
          <X className="h-4 w-4" />
        </button>
      </div>
    </div>
  );
}
