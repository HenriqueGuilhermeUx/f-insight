import { useState } from 'react';
import { Briefcase } from 'lucide-react';
import { launchNexOffice } from '@/services/nexofficeLaunchApi';

/** "Rotina do escritório" — clients, reviews, suitability expiry, documents and fees in NexOffice. */
export default function NexOfficeOfficeCard({ businessName }: { businessName?: string }) {
  const [opening, setOpening] = useState(false);
  const [error, setError] = useState('');

  async function open() {
    // Open synchronously so the browser does not block the new tab after the request.
    const tab = window.open('about:blank', '_blank');
    setOpening(true);
    setError('');
    try {
      const launch = await launchNexOffice(businessName);
      if (tab) tab.location.href = launch.url;
      else window.location.assign(launch.url);
    } catch (err) {
      tab?.close();
      setError(err instanceof Error ? err.message : 'Não foi possível abrir a gestão agora.');
    } finally {
      setOpening(false);
    }
  }

  return (
    <section className="mb-8 rounded-2xl border border-indigo-500/25 bg-indigo-500/10 p-5 flex flex-col md:flex-row md:items-center justify-between gap-4">
      <div>
        <h3 className="font-bold text-white mb-1">Rotina do escritório</h3>
        <p className="text-sm text-slate-300 leading-relaxed max-w-3xl">
          Clientes, revisões periódicas, vencimento de perfil, documentos e honorários no NexOffice. Posições e
          recomendações continuam somente no F-Insight.
        </p>
        {error && <p className="text-sm text-red-400 mt-2">{error}</p>}
      </div>
      <button
        type="button"
        onClick={open}
        disabled={opening}
        className="inline-flex items-center gap-2 rounded-xl bg-primary px-5 py-3 text-sm font-bold text-slate-950 hover:opacity-90 disabled:opacity-60"
      >
        <Briefcase className="w-4 h-4" />
        {opening ? 'Abrindo...' : 'Abrir gestão'}
      </button>
    </section>
  );
}
