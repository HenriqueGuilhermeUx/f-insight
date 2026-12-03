import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  AlertTriangle,
  BadgeCheck,
  Building2,
  Clock,
  Download,
  FileText,
  Fingerprint,
  Loader2,
  MessageCircle,
  Save,
  ShieldCheck,
  UserCheck,
} from 'lucide-react';
import { Layout } from '@/components/layout/Layout';
import { getWorkspaceStats } from '@/services/workspace';
import { loadAdvisorClientMessages, shortHash, type AdvisorClientMessage } from '@/services/advisorClientMessages';
import {
  buildHistoryCsv,
  downloadText,
  eventLabels,
  loadClientInstitutions,
  loadComplianceEvents,
  loadDirector,
  logHistoryExport,
  openPrintableDossier,
  saveClientInstitutions,
  saveDirector,
  summarizeMessages,
  verifyMessageChain,
  type ChainVerification,
  type ComplianceEvent,
} from '@/services/compliance';

const periods = [
  { id: '30', label: 'Últimos 30 dias', days: 30 },
  { id: '90', label: 'Últimos 90 dias', days: 90 },
  { id: '365', label: 'Últimos 12 meses', days: 365 },
  { id: 'all', label: 'Todo o histórico', days: 0 },
];

const DAY = 24 * 60 * 60 * 1000;

function formatDate(value?: string) {
  return value ? new Date(value).toLocaleString('pt-BR') : '—';
}

function Kpi({ label, value, hint, tone }: { label: string; value: number | string; hint: string; tone: 'ok' | 'warn' | 'neutral' }) {
  const colors = tone === 'warn'
    ? 'border-amber-500/30 bg-amber-500/10 text-amber-200'
    : tone === 'ok'
      ? 'border-emerald-500/20 bg-emerald-500/10 text-emerald-200'
      : 'border-slate-700/50 bg-slate-900/60 text-slate-200';
  return (
    <div className={`rounded-2xl border p-4 ${colors}`}>
      <p className="text-xs font-semibold uppercase tracking-wide opacity-80">{label}</p>
      <p className="mt-1 text-3xl font-black text-white">{value}</p>
      <p className="mt-1 text-xs opacity-80">{hint}</p>
    </div>
  );
}

export default function ComplianceCenter() {
  const stats = getWorkspaceStats();
  const tenant = stats.tenant;
  const clients = stats.clients;
  const clientNames = useMemo(() => Object.fromEntries(clients.map((client) => [client.id, client.name])), [clients]);

  const [messages, setMessages] = useState<AdvisorClientMessage[]>([]);
  const [events, setEvents] = useState<ComplianceEvent[]>([]);
  const [loading, setLoading] = useState(true);
  const [verification, setVerification] = useState<ChainVerification | null>(null);
  const [verifying, setVerifying] = useState(false);
  const [notice, setNotice] = useState('');
  const [director, setDirector] = useState({ name: '', email: '' });
  const [institutions, setInstitutions] = useState<Record<string, string>>({});
  const [exportClient, setExportClient] = useState('all');
  const [exportPeriod, setExportPeriod] = useState('90');

  async function refresh() {
    setLoading(true);
    try {
      const [loaded, loadedEvents, loadedDirector, loadedInstitutions] = await Promise.all([
        loadAdvisorClientMessages({ tenantId: tenant?.id, limit: 1000 }),
        loadComplianceEvents(tenant?.id),
        loadDirector(tenant?.id),
        loadClientInstitutions(tenant?.id),
      ]);
      setMessages(loaded);
      setEvents(loadedEvents);
      if (loadedDirector) setDirector(loadedDirector);
      setInstitutions(Object.fromEntries(Object.entries(loadedInstitutions).map(([id, list]) => [id, list.join(', ')])));
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void refresh();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tenant?.id]);

  const summary = useMemo(() => summarizeMessages(messages), [messages]);
  const auditable = messages.some((message) => Boolean(message.contentHash));
  const clientsWithoutContact = clients.filter((client) => {
    const last = summary.lastContactByClient[client.id];
    return !last || Date.now() - new Date(last).getTime() > 30 * DAY;
  });

  function filteredForExport() {
    const period = periods.find((item) => item.id === exportPeriod) || periods[1];
    return messages.filter((message) => {
      if (exportClient !== 'all' && message.clientId !== exportClient) return false;
      if (period.days && Date.now() - new Date(message.createdAt).getTime() > period.days * DAY) return false;
      return true;
    });
  }

  async function handleExportCsv() {
    const selected = filteredForExport();
    const period = periods.find((item) => item.id === exportPeriod)?.label || '';
    const suffix = exportClient === 'all' ? 'todos-clientes' : (clientNames[exportClient] || 'cliente').toLowerCase().replace(/[^a-z0-9]+/g, '-');
    downloadText(`historico-comunicacao-${suffix}-${new Date().toISOString().slice(0, 10)}.csv`, buildHistoryCsv(selected, clientNames));
    await logHistoryExport(tenant?.id, exportClient === 'all' ? undefined : exportClient, selected.length, period);
    setNotice(`${selected.length} mensagens exportadas. A exportação foi registrada no histórico de compliance.`);
    void loadComplianceEvents(tenant?.id).then(setEvents);
  }

  async function handleDossier() {
    if (exportClient === 'all') {
      setNotice('Escolha um cliente para gerar o dossiê.');
      return;
    }
    const selected = filteredForExport();
    const period = periods.find((item) => item.id === exportPeriod)?.label || '';
    const opened = openPrintableDossier({
      officeName: tenant?.brandName || tenant?.name || 'Escritório',
      directorName: director.name,
      clientName: clientNames[exportClient] || 'Cliente',
      period,
      messages: selected,
    });
    if (!opened) {
      setNotice('O navegador bloqueou a nova janela. Permita pop-ups para gerar o dossiê.');
      return;
    }
    await logHistoryExport(tenant?.id, exportClient, selected.length, `dossiê · ${period}`);
    void loadComplianceEvents(tenant?.id).then(setEvents);
  }

  async function handleVerify() {
    setVerifying(true);
    setNotice('');
    try {
      const { result, error } = await verifyMessageChain(tenant?.id);
      if (error) setNotice(error);
      setVerification(result);
      void loadComplianceEvents(tenant?.id).then(setEvents);
    } finally {
      setVerifying(false);
    }
  }

  async function handleSaveDirector() {
    const result = await saveDirector(tenant?.id, director);
    setNotice(result.ok ? 'Diretor responsável salvo.' : result.error || 'Não foi possível salvar.');
  }

  async function handleSaveInstitutions(clientId: string) {
    const list = (institutions[clientId] || '').split(',');
    const result = await saveClientInstitutions(clientId, list);
    setNotice(result.ok ? 'Instituições do cliente atualizadas.' : result.error || 'Não foi possível salvar.');
  }

  return (
    <Layout>
      <section className="mb-8 rounded-3xl border border-emerald-500/20 bg-gradient-to-br from-emerald-500/15 via-slate-900/80 to-slate-950 p-6 lg:p-8">
        <span className="mb-4 inline-flex items-center gap-2 rounded-full border border-emerald-500/20 bg-emerald-500/10 px-3 py-1 text-xs font-bold text-emerald-300">
          <ShieldCheck className="h-3.5 w-3.5" />
          Central de Compliance
        </span>
        <h1 className="mb-3 text-3xl font-black tracking-tight text-white lg:text-5xl">Painel do diretor responsável</h1>
        <p className="max-w-4xl text-lg leading-relaxed text-slate-300">
          Toda a comunicação assessor–cliente em um só lugar: mensagens sinalizadas, ciência dos clientes, clientes sem contato,
          verificação de integridade e exportação do histórico, inclusive para quem atende por mais de uma corretora.
        </p>
        {!auditable && !loading && (
          <p className="mt-4 rounded-xl border border-amber-500/30 bg-amber-500/10 p-3 text-sm text-amber-200">
            Ainda não há mensagens com selo de integridade. Elas aparecem assim que a equipe enviar mensagens com a conta conectada ao escritório.
          </p>
        )}
        {notice && <p className="mt-4 text-sm text-emerald-300" role="status">{notice}</p>}
      </section>

      <section className="mb-8 grid grid-cols-2 gap-4 lg:grid-cols-5">
        <Kpi label="Mensagens" value={loading ? '…' : summary.total} hint="no histórico carregado" tone="neutral" />
        <Kpi label="Sinalizadas" value={loading ? '…' : summary.flagged.length} hint="termos de compra/venda ou urgência" tone={summary.flagged.length ? 'warn' : 'ok'} />
        <Kpi label="Sem ciência" value={loading ? '…' : summary.awaitingAcknowledgement.length} hint="enviadas ao cliente" tone={summary.awaitingAcknowledgement.length ? 'warn' : 'ok'} />
        <Kpi label="Dúvidas sem resposta" value={loading ? '…' : summary.unansweredClientQuestions.length} hint="perguntas de clientes" tone={summary.unansweredClientQuestions.length ? 'warn' : 'ok'} />
        <Kpi label="Sem contato 30+ dias" value={loading ? '…' : clientsWithoutContact.length} hint={`de ${clients.length} clientes`} tone={clientsWithoutContact.length ? 'warn' : 'ok'} />
      </section>

      <section className="mb-8 grid grid-cols-1 gap-6 xl:grid-cols-2">
        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-1 flex items-center gap-2 text-xl font-bold text-white"><Fingerprint className="h-5 w-5 text-emerald-300" /> Integridade do histórico</h2>
          <p className="mb-4 text-sm text-slate-400">
            Cada mensagem é encadeada à anterior por um selo SHA-256 gerado no servidor. Se alguém alterar um registro direto no banco, a verificação aponta onde.
          </p>
          <button
            onClick={() => void handleVerify()}
            disabled={verifying}
            className="inline-flex items-center gap-2 rounded-xl bg-emerald-400 px-5 py-3 text-sm font-black text-slate-950 hover:bg-emerald-300 disabled:opacity-60"
          >
            {verifying ? <Loader2 className="h-4 w-4 animate-spin" /> : <BadgeCheck className="h-4 w-4" />}
            Verificar agora
          </button>
          {verification && (
            <div className={`mt-4 rounded-2xl border p-4 text-sm ${verification.broken ? 'border-rose-500/30 bg-rose-500/10 text-rose-200' : 'border-emerald-500/20 bg-emerald-500/10 text-emerald-200'}`}>
              {verification.broken
                ? `${verification.broken} de ${verification.total} registros não conferem. Primeiro registro divergente: ${verification.firstBrokenId}.`
                : `${verification.total} registros conferidos, nenhuma divergência.`}
              {verification.lastHash && <p className="mt-1 font-mono text-xs opacity-80">Último selo: {shortHash(verification.lastHash)}</p>}
              <p className="mt-1 text-xs opacity-80">Verificado em {formatDate(verification.verifiedAt)}</p>
            </div>
          )}
        </div>

        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-1 flex items-center gap-2 text-xl font-bold text-white"><Download className="h-5 w-5 text-cyan-300" /> Exportar histórico</h2>
          <p className="mb-4 text-sm text-slate-400">Planilha completa (com selos) ou dossiê do cliente pronto para salvar em PDF. Toda exportação fica registrada.</p>
          <div className="mb-4 grid grid-cols-1 gap-3 sm:grid-cols-2">
            <select value={exportClient} onChange={(event) => setExportClient(event.target.value)} className="rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white">
              <option value="all">Todos os clientes</option>
              {clients.map((client) => <option key={client.id} value={client.id}>{client.name}</option>)}
            </select>
            <select value={exportPeriod} onChange={(event) => setExportPeriod(event.target.value)} className="rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white">
              {periods.map((period) => <option key={period.id} value={period.id}>{period.label}</option>)}
            </select>
          </div>
          <div className="flex flex-col gap-3 sm:flex-row">
            <button onClick={() => void handleExportCsv()} className="inline-flex items-center justify-center gap-2 rounded-xl bg-cyan-400 px-5 py-3 text-sm font-black text-slate-950 hover:bg-cyan-300">
              <Download className="h-4 w-4" /> Planilha (CSV)
            </button>
            <button onClick={() => void handleDossier()} className="inline-flex items-center justify-center gap-2 rounded-xl border border-cyan-500/40 px-5 py-3 text-sm font-bold text-cyan-200 hover:border-cyan-300">
              <FileText className="h-4 w-4" /> Dossiê do cliente (PDF)
            </button>
          </div>
        </div>
      </section>

      <section className="mb-8 grid grid-cols-1 gap-6 xl:grid-cols-2">
        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-4 flex items-center gap-2 text-xl font-bold text-white"><AlertTriangle className="h-5 w-5 text-amber-300" /> Para revisar</h2>
          {summary.flagged.length === 0 && summary.unansweredClientQuestions.length === 0 ? (
            <p className="text-sm text-slate-400">Nada pendente. Mensagens com termos de compra/venda ou urgência e dúvidas de clientes sem resposta aparecem aqui.</p>
          ) : (
            <div className="max-h-[420px] space-y-3 overflow-y-auto pr-1">
              {[...summary.flagged, ...summary.unansweredClientQuestions].slice(0, 30).map((message) => (
                <article key={`${message.id}-${message.senderRole}`} className="rounded-2xl border border-slate-700/40 bg-slate-950/50 p-4">
                  <p className="text-xs text-slate-400">
                    {message.senderRole === 'client' ? 'Dúvida do cliente' : `Sinalizada: ${(message.complianceFlags || []).join(', ')}`}
                    {' · '}{(message.clientId && clientNames[message.clientId]) || 'Cliente'} · {formatDate(message.createdAt)}
                  </p>
                  <h3 className="mt-1 font-bold text-white">{message.subject}</h3>
                  <p className="mt-1 line-clamp-3 text-sm text-slate-300">{message.body}</p>
                </article>
              ))}
            </div>
          )}
        </div>

        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-4 flex items-center gap-2 text-xl font-bold text-white"><Clock className="h-5 w-5 text-cyan-300" /> Clientes sem contato há 30+ dias</h2>
          {clientsWithoutContact.length === 0 ? (
            <p className="text-sm text-slate-400">Todos os clientes tiveram contato registrado nos últimos 30 dias.</p>
          ) : (
            <div className="max-h-[420px] space-y-2 overflow-y-auto pr-1">
              {clientsWithoutContact.map((client) => (
                <div key={client.id} className="flex items-center justify-between gap-3 rounded-2xl border border-slate-700/40 bg-slate-950/50 p-3">
                  <div>
                    <p className="font-semibold text-white">{client.name}</p>
                    <p className="text-xs text-slate-400">Último contato: {formatDate(summary.lastContactByClient[client.id])}</p>
                  </div>
                  <Link to="/admin/contato" className="inline-flex items-center gap-1 text-xs font-bold text-cyan-300 hover:text-cyan-200">
                    <MessageCircle className="h-4 w-4" /> Escrever
                  </Link>
                </div>
              ))}
            </div>
          )}
        </div>
      </section>

      <section className="mb-8 grid grid-cols-1 gap-6 xl:grid-cols-[0.8fr_1.2fr]">
        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-1 flex items-center gap-2 text-xl font-bold text-white"><UserCheck className="h-5 w-5 text-emerald-300" /> Diretor responsável</h2>
          <p className="mb-4 text-sm text-slate-400">Aparece nos dossiês exportados.</p>
          <div className="space-y-3">
            <input value={director.name} onChange={(event) => setDirector({ ...director, name: event.target.value })} placeholder="Nome completo" maxLength={120} className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white placeholder:text-slate-500" />
            <input value={director.email} onChange={(event) => setDirector({ ...director, email: event.target.value })} placeholder="E-mail" type="email" maxLength={160} className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white placeholder:text-slate-500" />
            <button onClick={() => void handleSaveDirector()} className="inline-flex items-center gap-2 rounded-xl bg-emerald-400 px-5 py-3 text-sm font-black text-slate-950 hover:bg-emerald-300">
              <Save className="h-4 w-4" /> Salvar
            </button>
          </div>
        </div>

        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-1 flex items-center gap-2 text-xl font-bold text-white"><Building2 className="h-5 w-5 text-cyan-300" /> Instituições de cada cliente</h2>
          <p className="mb-4 text-sm text-slate-400">Para assessores não exclusivos: registre em quais corretoras o cliente é atendido (separe por vírgula).</p>
          <div className="max-h-[360px] space-y-2 overflow-y-auto pr-1">
            {clients.length === 0 && <p className="text-sm text-slate-400">Cadastre clientes para registrar as instituições.</p>}
            {clients.map((client) => (
              <div key={client.id} className="flex flex-col gap-2 rounded-2xl border border-slate-700/40 bg-slate-950/50 p-3 sm:flex-row sm:items-center">
                <p className="min-w-[160px] font-semibold text-white">{client.name}</p>
                <input
                  value={institutions[client.id] || ''}
                  onChange={(event) => setInstitutions({ ...institutions, [client.id]: event.target.value })}
                  placeholder="Ex.: XP Investimentos, BTG Pactual"
                  className="flex-1 rounded-xl border border-slate-700/50 bg-slate-950/70 px-3 py-2 text-sm text-white placeholder:text-slate-500"
                />
                <button onClick={() => void handleSaveInstitutions(client.id)} className="rounded-xl border border-cyan-500/40 px-3 py-2 text-xs font-bold text-cyan-200 hover:border-cyan-300">
                  Salvar
                </button>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="mb-8 rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
        <h2 className="mb-4 text-xl font-bold text-white">Trilha de auditoria</h2>
        {events.length === 0 ? (
          <p className="text-sm text-slate-400">Os eventos (envios, leituras, ciências, exportações e verificações) aparecem aqui.</p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="text-xs uppercase text-slate-500">
                <tr><th className="py-2 pr-4">Quando</th><th className="py-2 pr-4">Evento</th><th className="py-2 pr-4">Cliente</th><th className="py-2">Detalhes</th></tr>
              </thead>
              <tbody className="text-slate-300">
                {events.map((event) => (
                  <tr key={event.id} className="border-t border-slate-700/40">
                    <td className="py-2 pr-4 whitespace-nowrap">{formatDate(event.createdAt)}</td>
                    <td className="py-2 pr-4">{eventLabels[event.eventType] || event.eventType}</td>
                    <td className="py-2 pr-4">{(event.clientId && clientNames[event.clientId]) || '—'}</td>
                    <td className="py-2 text-xs text-slate-400">{Object.keys(event.details || {}).length ? JSON.stringify(event.details) : '—'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>

      <p className="text-xs leading-relaxed text-slate-500">
        A Central de Compliance apoia os controles internos do escritório. Ela não substitui a análise do diretor responsável,
        as regras da corretora nem orientação jurídica.
      </p>
    </Layout>
  );
}
