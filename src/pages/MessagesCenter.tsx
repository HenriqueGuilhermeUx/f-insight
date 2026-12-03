import { useEffect, useMemo, useState, type FormEvent } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { AlertTriangle, BadgeCheck, CheckCircle2, Eye, Fingerprint, MessageCircle, Send, ShieldCheck, Users } from 'lucide-react';
import { Layout } from '@/components/layout/Layout';
import { useAuth } from '@/context/AuthContext';
import { getWorkspaceStats } from '@/services/workspace';
import {
  acknowledgeMessage,
  checkMessageCompliance,
  loadAdvisorClientMessages,
  markMessageRead,
  sendAdvisorClientMessage,
  shortHash,
  topicLabels,
  type AdvisorClientMessage,
  type MessageTopic,
} from '@/services/advisorClientMessages';

/** Instituições mais comuns, para sugerir no campo (o assessor pode digitar outra). */
const commonInstitutions = ['XP Investimentos', 'BTG Pactual', 'Itaú', 'Safra', 'Genial', 'Warren', 'Ágora', 'Inter', 'Nu Invest', 'Órama'];

const templates = [
  {
    label: 'Relatório publicado',
    topic: 'report' as MessageTopic,
    subject: 'Novo material disponível no portal',
    body: 'Olá! Publiquei um material educativo no portal para apoiar nossa próxima conversa. Use como ponto de partida e me avise se quiser marcar uma reunião para entender os principais pontos.',
  },
  {
    label: 'Cenário macro',
    topic: 'macro' as MessageTopic,
    subject: 'Atualização sobre juros, inflação e dólar',
    body: 'Olá! Atualizei o cenário macro no portal com pontos sobre juros, inflação e dólar. Vale acompanhar esses fatores antes da nossa próxima reunião.',
  },
  {
    label: 'Notícia relevante',
    topic: 'news' as MessageTopic,
    subject: 'Notícia de mercado para acompanhar',
    body: 'Olá! Separei uma notícia de mercado que pode ajudar no acompanhamento do cenário econômico. O objetivo é informativo e educativo.',
  },
  {
    label: 'Agendar conversa',
    topic: 'meeting' as MessageTopic,
    subject: 'Pedido de reunião',
    body: 'Olá! Gostaria de marcar uma conversa para entender melhor os materiais publicados no portal e tirar dúvidas sobre o cenário atual.',
  },
];

function formatDate(value: string) {
  return new Date(value).toLocaleString('pt-BR');
}

function roleLabel(role: string) {
  if (role === 'client') return 'Cliente';
  if (role === 'admin') return 'Admin';
  return 'Assessor';
}

export default function MessagesCenter() {
  const { user } = useAuth();
  const stats = getWorkspaceStats();
  const tenant = stats.tenant;
  const advisor = stats.advisors[0];
  const defaultClient = stats.clients[0];
  const [selectedClientId, setSelectedClientId] = useState(defaultClient?.id || '');
  const selectedClient = useMemo(
    () => stats.clients.find((client) => client.id === selectedClientId) || defaultClient,
    [stats.clients, selectedClientId, defaultClient]
  );

  const [searchParams] = useSearchParams();
  const initialTopic = searchParams.get('topic') as MessageTopic | null;
  const [topic, setTopic] = useState<MessageTopic>(
    initialTopic && initialTopic in topicLabels ? initialTopic : user?.role === 'client' ? 'question' : 'education'
  );
  const [subject, setSubject] = useState(searchParams.get('subject') || '');
  const [body, setBody] = useState(searchParams.get('body') || '');
  const [institution, setInstitution] = useState('');
  const [reviewed, setReviewed] = useState(false);
  const isStaff = user?.role === 'admin' || user?.role === 'advisor';
  const [messages, setMessages] = useState<AdvisorClientMessage[]>([]);
  const [loading, setLoading] = useState(true);
  const [sending, setSending] = useState(false);
  const [feedback, setFeedback] = useState('');

  const compliance = checkMessageCompliance(`${subject} ${body}`);
  const needsReview = compliance.flagged.length > 0;
  const canSend = Boolean(user && selectedClient && subject.trim() && body.trim() && compliance.ok && (!needsReview || reviewed));

  async function refreshMessages() {
    setLoading(true);
    try {
      const data = await loadAdvisorClientMessages({ clientId: selectedClient?.id, limit: 60 });
      setMessages(data);
      // Quem recebe a mensagem registra a leitura ao abrir o histórico.
      data
        .filter((message) => message.source === 'supabase' && !message.readAt)
        .filter((message) => (user?.role === 'client' ? message.senderRole !== 'client' : message.senderRole === 'client'))
        .forEach((message) => { void markMessageRead(message.id); });
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void refreshMessages();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selectedClientId]);

  function applyTemplate(template: typeof templates[number]) {
    setTopic(template.topic);
    setSubject(template.subject);
    setBody(template.body);
  }

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();
    if (!user || !selectedClient || !canSend) return;

    setSending(true);
    setFeedback('');
    try {
      const result = await sendAdvisorClientMessage({
        tenantId: tenant?.id,
        advisorId: advisor?.id,
        clientId: selectedClient.id,
        clientName: selectedClient.name,
        senderRole: user.role,
        senderName: user.fullName,
        subject,
        body,
        topic,
        institution,
        reviewedConfirmation: reviewed,
      });

      if (!result.message) {
        setFeedback(result.error || 'Não foi possível enviar.');
        return;
      }

      setSubject('');
      setBody('');
      setReviewed(false);
      setTopic(user.role === 'client' ? 'question' : 'education');
      setFeedback(
        result.persisted
          ? `Mensagem registrada no histórico auditável${result.message.chainSeq ? ` (registro nº ${result.message.chainSeq})` : ''}. O próximo passo foi criado automaticamente.`
          : 'Mensagem salva neste aparelho. Ela só entra no histórico auditável quando sua conta estiver conectada ao escritório.'
      );
      await refreshMessages();
    } finally {
      setSending(false);
    }
  }

  async function handleAcknowledge(messageId: string) {
    const result = await acknowledgeMessage(messageId);
    setFeedback(result.ok ? 'Ciência registrada com data e hora.' : result.error || 'Não foi possível registrar a ciência.');
    await refreshMessages();
  }

  return (
    <Layout>
      <section className="mb-8 rounded-3xl border border-primary/20 bg-gradient-to-br from-primary/15 via-slate-900/80 to-slate-950 p-6 lg:p-8">
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-6">
          <div>
            <span className="inline-flex items-center gap-2 rounded-full border border-primary/20 bg-primary/10 px-3 py-1 text-xs font-bold text-primary mb-4">
              <MessageCircle className="w-3.5 h-3.5" />
              Comunicação
            </span>
            <h1 className="text-3xl lg:text-5xl font-black tracking-tight text-white mb-4">Conversa registrada, com histórico auditável.</h1>
            <p className="text-slate-300 text-lg leading-relaxed max-w-4xl">
              Cada mensagem recebe data, autor e um selo de integridade. Ninguém edita nem apaga o que foi enviado, e o cliente confirma a leitura com um toque.
            </p>
            {user?.role === 'admin' && (
              <Link to="/admin/compliance" className="mt-4 inline-flex items-center gap-2 text-sm font-bold text-emerald-300 hover:text-emerald-200">
                <ShieldCheck className="h-4 w-4" /> Abrir Central de Compliance
              </Link>
            )}
          </div>
          <div className="rounded-2xl border border-emerald-500/20 bg-emerald-500/10 p-5 min-w-[260px]">
            <ShieldCheck className="w-6 h-6 text-emerald-400 mb-3" />
            <h3 className="font-bold text-white mb-2">Pronto para o diretor responsável</h3>
            <p className="text-sm text-slate-300 leading-relaxed">Linguagem verificada antes do envio, mensagens sinalizadas para revisão e exportação do histórico.</p>
          </div>
        </div>
      </section>

      <section className="grid grid-cols-1 xl:grid-cols-[0.95fr_1.05fr] gap-6">
        <form onSubmit={handleSubmit} className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-5 lg:p-6">
          <h2 className="text-2xl font-bold text-white mb-2">Nova mensagem</h2>
          <p className="text-sm text-slate-400 mb-5">Escolha o cliente, o tema e registre a conversa.</p>

          {user?.role !== 'client' && (
            <label className="block mb-4">
              <span className="block text-sm font-semibold text-slate-300 mb-2">Cliente</span>
              <select
                value={selectedClientId}
                onChange={(event) => setSelectedClientId(event.target.value)}
                className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white focus:outline-none focus:border-primary/50"
              >
                {stats.clients.map((client) => (
                  <option key={client.id} value={client.id}>{client.name} · {client.profile}</option>
                ))}
              </select>
            </label>
          )}

          <label className="block mb-4">
            <span className="block text-sm font-semibold text-slate-300 mb-2">Tema</span>
            <select
              value={topic}
              onChange={(event) => setTopic(event.target.value as MessageTopic)}
              className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white focus:outline-none focus:border-primary/50"
            >
              {(Object.keys(topicLabels) as MessageTopic[]).map((key) => (
                <option key={key} value={key}>{topicLabels[key]}</option>
              ))}
            </select>
          </label>

          {isStaff && (
            <label className="block mb-4">
              <span className="block text-sm font-semibold text-slate-300 mb-2">Instituição relacionada (opcional)</span>
              <input
                value={institution}
                onChange={(event) => setInstitution(event.target.value)}
                list="finsight-institutions"
                maxLength={60}
                placeholder="Ex.: XP Investimentos, BTG Pactual"
                className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white placeholder:text-slate-500 focus:outline-none focus:border-primary/50"
              />
              <datalist id="finsight-institutions">
                {commonInstitutions.map((name) => <option key={name} value={name} />)}
              </datalist>
              <span className="mt-1 block text-xs text-slate-500">Para quem atende por mais de uma corretora: o histórico fica separado por instituição.</span>
            </label>
          )}

          <label className="block mb-4">
            <span className="block text-sm font-semibold text-slate-300 mb-2">Assunto</span>
            <input
              value={subject}
              onChange={(event) => setSubject(event.target.value)}
              placeholder="Ex.: Novo material no portal"
              className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white placeholder:text-slate-500 focus:outline-none focus:border-primary/50"
            />
          </label>

          <label className="block mb-4">
            <span className="block text-sm font-semibold text-slate-300 mb-2">Mensagem</span>
            <textarea
              value={body}
              onChange={(event) => setBody(event.target.value)}
              rows={8}
              placeholder="Escreva uma mensagem educativa e objetiva..."
              className="w-full rounded-xl border border-slate-700/50 bg-slate-950/70 px-4 py-3 text-white placeholder:text-slate-500 focus:outline-none focus:border-primary/50"
            />
          </label>

          <div className={`rounded-2xl border p-4 mb-4 ${!compliance.ok ? 'border-rose-500/30 bg-rose-500/10' : needsReview ? 'border-amber-500/20 bg-amber-500/10' : 'border-emerald-500/20 bg-emerald-500/10'}`}>
            <div className="flex gap-3">
              {compliance.ok && !needsReview
                ? <CheckCircle2 className="w-5 h-5 shrink-0 mt-0.5 text-emerald-400" />
                : <AlertTriangle className={`w-5 h-5 shrink-0 mt-0.5 ${compliance.ok ? 'text-amber-400' : 'text-rose-400'}`} />}
              <div>
                <p className="text-sm font-bold text-white">Validação de linguagem</p>
                <p className="text-sm text-slate-300 mt-1">{compliance.warning}</p>
                {compliance.found.length > 0 && (
                  <p className="text-xs text-slate-400 mt-1">Termos encontrados: {compliance.found.join(', ')}</p>
                )}
                {compliance.ok && needsReview && (
                  <label className="mt-3 flex items-start gap-2 text-sm text-slate-200">
                    <input type="checkbox" checked={reviewed} onChange={(event) => setReviewed(event.target.checked)} className="mt-1" />
                    Revisei o texto: é informativo/educativo, não é recomendação individual nem promessa de resultado.
                  </label>
                )}
              </div>
            </div>
          </div>

          <div className="mb-5">
            <p className="text-sm font-semibold text-slate-300 mb-2">Modelos rápidos</p>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
              {templates.map((template) => (
                <button
                  key={template.label}
                  type="button"
                  onClick={() => applyTemplate(template)}
                  className="rounded-xl border border-slate-700/50 bg-slate-950/50 p-3 text-left text-sm text-slate-300 hover:border-primary/40 hover:text-white transition-colors"
                >
                  {template.label}
                </button>
              ))}
            </div>
          </div>

          <button
            disabled={!canSend || sending}
            className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-primary px-5 py-3 text-sm font-bold text-white hover:bg-primary/90 disabled:opacity-50 disabled:cursor-not-allowed transition-colors"
          >
            <Send className="w-4 h-4" />
            {sending ? 'Enviando...' : 'Enviar mensagem'}
          </button>
          {feedback && <p className="text-sm text-emerald-300 mt-3" role="status">{feedback}</p>}
        </form>

        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-5 lg:p-6">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 mb-5">
            <div>
              <h2 className="text-2xl font-bold text-white">Histórico</h2>
              <p className="text-sm text-slate-400">{selectedClient?.name || 'Cliente'} · {selectedClient?.profile || 'perfil'}</p>
            </div>
            <div className="rounded-xl border border-slate-700/50 bg-slate-950/50 px-3 py-2 text-xs text-slate-400 flex items-center gap-2">
              <Users className="w-4 h-4 text-primary" />
              {messages.length} mensagens
            </div>
          </div>

          <div className="space-y-3 max-h-[720px] overflow-y-auto pr-1">
            {loading ? (
              Array.from({ length: 4 }).map((_, index) => <div key={index} className="h-28 rounded-2xl bg-slate-950/50 skeleton" />)
            ) : messages.length === 0 ? (
              <div className="rounded-2xl border border-slate-700/40 bg-slate-950/50 p-6 text-center">
                <MessageCircle className="w-10 h-10 text-slate-600 mx-auto mb-3" />
                <p className="text-slate-300 font-semibold">Nenhuma mensagem ainda.</p>
                <p className="text-sm text-slate-500 mt-1">Envie a primeira atualização para iniciar o histórico.</p>
              </div>
            ) : messages.map((message) => (
              <article key={message.id} className="rounded-2xl border border-slate-700/40 bg-slate-950/50 p-4">
                <div className="flex flex-wrap items-center gap-2 mb-2">
                  <span className="rounded-full bg-primary/10 px-2.5 py-1 text-[11px] font-bold text-primary">{topicLabels[message.topic] || message.topic}</span>
                  <span className="rounded-full bg-slate-800 px-2.5 py-1 text-[11px] font-bold text-slate-300">{roleLabel(message.senderRole)}</span>
                </div>
                <h3 className="font-bold text-white">{message.subject}</h3>
                <p className="text-xs text-slate-400 mt-1">
                  {message.senderName} · {formatDate(message.createdAt)}
                  {message.institution ? ` · ${message.institution}` : ''}
                </p>
                <p className="text-sm text-slate-200 leading-relaxed whitespace-pre-wrap mt-3">{message.body}</p>
                <div className="mt-3 flex flex-wrap items-center gap-2 text-[11px]">
                  {message.contentHash ? (
                    <span title={message.contentHash} className="inline-flex items-center gap-1 rounded-full border border-emerald-500/20 bg-emerald-500/10 px-2.5 py-1 font-semibold text-emerald-300">
                      <Fingerprint className="h-3 w-3" /> Registro nº {message.chainSeq} · {shortHash(message.contentHash)}
                    </span>
                  ) : (
                    <span className="rounded-full border border-slate-700 px-2.5 py-1 text-slate-400">
                      {message.synced ? 'Registrado' : 'Só neste aparelho'}
                    </span>
                  )}
                  {message.complianceFlags && message.complianceFlags.length > 0 && (
                    <span className="inline-flex items-center gap-1 rounded-full border border-amber-500/20 bg-amber-500/10 px-2.5 py-1 font-semibold text-amber-300">
                      <AlertTriangle className="h-3 w-3" /> Sinalizada para revisão
                    </span>
                  )}
                  {message.acknowledgedAt ? (
                    <span className="inline-flex items-center gap-1 rounded-full border border-cyan-500/20 bg-cyan-500/10 px-2.5 py-1 font-semibold text-cyan-300">
                      <BadgeCheck className="h-3 w-3" /> Ciência em {formatDate(message.acknowledgedAt)}
                    </span>
                  ) : message.readAt ? (
                    <span className="inline-flex items-center gap-1 rounded-full border border-slate-600 px-2.5 py-1 text-slate-300">
                      <Eye className="h-3 w-3" /> Lida em {formatDate(message.readAt)}
                    </span>
                  ) : null}
                  {user?.role === 'client' && message.senderRole !== 'client' && message.source === 'supabase' && !message.acknowledgedAt && (
                    <button
                      type="button"
                      onClick={() => void handleAcknowledge(message.id)}
                      className="inline-flex items-center gap-1 rounded-full bg-cyan-400 px-3 py-1 font-bold text-slate-950 hover:bg-cyan-300"
                    >
                      <BadgeCheck className="h-3 w-3" /> Li e entendi
                    </button>
                  )}
                </div>
              </article>
            ))}
          </div>
        </div>
      </section>
    </Layout>
  );
}
