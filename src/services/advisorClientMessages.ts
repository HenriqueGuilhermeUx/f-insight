import { supabase, isSupabaseConfigured } from '@/lib/supabase';
import { type AuthRole } from '@/context/AuthContext';
import { createFollowUp, type FollowUpReason } from '@/services/followUpEngine';

export type MessageTopic = 'report' | 'news' | 'macro' | 'education' | 'meeting' | 'question';
export type MessageStatus = 'sent' | 'read' | 'archived';

export interface AdvisorClientMessage {
  id: string;
  tenantId?: string;
  advisorId?: string;
  clientId?: string;
  clientName?: string;
  senderRole: AuthRole;
  senderName: string;
  subject: string;
  body: string;
  topic: MessageTopic;
  status: MessageStatus;
  createdAt: string;
  source: 'local' | 'supabase';
  synced?: boolean;
  /** Campos do histórico auditável (migration finsight_compliance_channel.sql). */
  chainSeq?: number;
  contentHash?: string;
  prevHash?: string;
  institution?: string;
  complianceFlags?: string[];
  reviewedConfirmation?: boolean;
  readAt?: string;
  acknowledgedAt?: string;
}

export interface SendMessageInput {
  tenantId?: string;
  advisorId?: string;
  clientId?: string;
  clientName?: string;
  senderRole: AuthRole;
  senderName: string;
  subject: string;
  body: string;
  topic: MessageTopic;
  institution?: string;
  /** Confirmação do remetente de que revisou um texto sinalizado. */
  reviewedConfirmation?: boolean;
}

const STORAGE_KEY = 'f-insight-advisor-client-messages';

export const topicLabels: Record<MessageTopic, string> = {
  report: 'Relatório',
  news: 'Notícia / mercado',
  macro: 'Cenário macro',
  education: 'Educação financeira',
  meeting: 'Pedido de reunião',
  question: 'Dúvida do cliente',
};

/** Promessas que nunca podem ser enviadas. */
const blockedTerms = [
  'preço-alvo garantido',
  'rentabilidade garantida',
  'retorno garantido',
  'garantia de lucro',
  'lucro garantido',
  'sem risco',
  'risco zero',
  'recomendação personalizada automática',
];

/** Termos que podem ter uso legítimo, mas vão para revisão do diretor responsável. */
const attentionTerms = [
  'compre',
  'comprar',
  'venda',
  'vender',
  'ordem',
  'aporte agora',
  'oportunidade imperdível',
  'última chance',
  'dica quente',
];

const FULL_COLUMNS =
  'id,tenant_id,advisor_id,client_id,sender_role,subject,body,topic,status,created_at,chain_seq,content_hash,prev_hash,institution,compliance_flags,reviewed_confirmation,read_at,acknowledged_at';
const LEGACY_COLUMNS = 'id,tenant_id,advisor_id,client_id,sender_role,subject,body,topic,status,created_at';

function now() {
  return new Date().toISOString();
}

function addDays(days: number) {
  const date = new Date();
  date.setDate(date.getDate() + days);
  return date.toISOString();
}

function makeLocalId() {
  return `msg_${Math.random().toString(36).slice(2, 9)}_${Date.now().toString(36)}`;
}

export function isUuid(value?: string) {
  return Boolean(value && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value));
}

/** Coluna inexistente: a migration do canal auditável ainda não foi aplicada. */
function isMissingColumn(error: { code?: string; message?: string } | null) {
  if (!error) return false;
  return error.code === '42703' || error.code === 'PGRST204' || /column .* does not exist|schema cache/i.test(error.message || '');
}

function readLocalMessages(): AdvisorClientMessage[] {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    return raw ? JSON.parse(raw) as AdvisorClientMessage[] : [];
  } catch {
    return [];
  }
}

function saveLocalMessages(messages: AdvisorClientMessage[]) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(messages.slice(0, 250)));
  } catch {
    // Armazenamento local indisponível: segue só com o servidor.
  }
}

function toStableKey(message: Pick<AdvisorClientMessage, 'subject' | 'body' | 'senderRole'>) {
  return `${message.senderRole}|${message.subject}|${message.body}`;
}

// eslint-disable-next-line @typescript-eslint/no-explicit-any
function mapSupabaseRow(row: any): AdvisorClientMessage {
  return {
    id: String(row.id),
    tenantId: row.tenant_id || undefined,
    advisorId: row.advisor_id || undefined,
    clientId: row.client_id || undefined,
    senderRole: row.sender_role || 'advisor',
    senderName: row.sender_role === 'client' ? 'Cliente' : row.sender_role === 'admin' ? 'Admin' : 'Assessor',
    subject: row.subject || 'Mensagem',
    body: row.body || '',
    topic: row.topic || 'education',
    status: row.status || 'sent',
    createdAt: row.created_at || now(),
    source: 'supabase',
    synced: true,
    chainSeq: row.chain_seq ?? undefined,
    contentHash: row.content_hash || undefined,
    prevHash: row.prev_hash || undefined,
    institution: row.institution || undefined,
    complianceFlags: Array.isArray(row.compliance_flags) ? row.compliance_flags : [],
    reviewedConfirmation: Boolean(row.reviewed_confirmation),
    readAt: row.read_at || undefined,
    acknowledgedAt: row.acknowledged_at || undefined,
  };
}

function topicToReason(topic: MessageTopic): FollowUpReason {
  if (topic === 'report') return 'report';
  if (topic === 'macro') return 'macro';
  if (topic === 'news') return 'news';
  if (topic === 'meeting') return 'meeting';
  return 'content';
}

function createFollowUpAfterMessage(input: SendMessageInput, message: AdvisorClientMessage) {
  const clientName = input.clientName || 'Cliente';
  const isClientRequest = input.senderRole === 'client';
  const reason = topicToReason(input.topic);

  createFollowUp({
    tenantId: input.tenantId,
    advisorId: input.advisorId,
    clientId: input.clientId,
    clientName,
    clientProfile: 'moderado',
    title: isClientRequest ? `Responder cliente: ${message.subject}` : `Acompanhar retorno: ${message.subject}`,
    reason,
    priority: isClientRequest || input.topic === 'meeting' ? 'alta' : 'media',
    suggestedAction: isClientRequest
      ? 'Responder a dúvida do cliente e registrar o próximo passo da conversa.'
      : 'Verificar se o cliente leu a mensagem e se precisa de explicação ou reunião.',
    script: isClientRequest
      ? `Cliente enviou: "${message.subject}". Preparar resposta educativa e orientar próximos passos sem promessa ou recomendação automática.`
      : `Mensagem enviada sobre "${message.subject}". Fazer follow-up curto para confirmar leitura, dúvidas e necessidade de reunião.`,
    dueAt: addDays(isClientRequest ? 1 : 2),
    source: 'local',
  });
}

export interface ComplianceCheck {
  ok: boolean;
  /** Termos que impedem o envio (promessas). */
  blocked: string[];
  /** Termos que exigem confirmação e ficam sinalizados para revisão. */
  flagged: string[];
  /** Compatibilidade com telas antigas: todos os termos encontrados. */
  found: string[];
  warning: string;
}

function findTerms(text: string, terms: string[]) {
  const normalized = ` ${text.toLowerCase().replace(/[^\p{L}\p{N}\s-]/gu, ' ')} `;
  return terms.filter((term) => normalized.includes(` ${term} `) || normalized.includes(` ${term}`));
}

export function checkMessageCompliance(text: string): ComplianceCheck {
  const blocked = findTerms(text, blockedTerms);
  const flagged = findTerms(text, attentionTerms);

  let warning = 'Mensagem dentro do padrão educativo/orientativo.';
  if (blocked.length) {
    warning = 'A mensagem contém promessa de resultado ou ausência de risco. Reescreva antes de enviar.';
  } else if (flagged.length) {
    warning = 'A mensagem tem termos de compra/venda ou urgência. Pode ser enviada após sua confirmação e ficará sinalizada para o diretor responsável.';
  }

  return { ok: blocked.length === 0, blocked, flagged, found: [...blocked, ...flagged], warning };
}

export async function loadAdvisorClientMessages(filters?: { clientId?: string; limit?: number; tenantId?: string }) {
  const local = readLocalMessages();
  let merged = [...local];

  if (isSupabaseConfigured && supabase) {
    const build = (columns: string) => {
      let query = supabase!
        .from('advisor_client_messages')
        .select(columns)
        .order('created_at', { ascending: false })
        .limit(filters?.limit || 50);
      if (filters?.clientId && isUuid(filters.clientId)) query = query.eq('client_id', filters.clientId);
      if (filters?.tenantId && isUuid(filters.tenantId)) query = query.eq('tenant_id', filters.tenantId);
      return query;
    };

    const full = await build(FULL_COLUMNS);
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    let data: any[] | null = full.data as any[] | null;
    let error = full.error;
    if (isMissingColumn(error)) {
      const legacy = await build(LEGACY_COLUMNS);
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      data = legacy.data as any[] | null;
      error = legacy.error;
    }

    if (!error && Array.isArray(data)) {
      const remote = data.map(mapSupabaseRow);
      const remoteKeys = new Set(remote.map(toStableKey));
      // Versão do servidor prevalece; locais só ficam se ainda não sincronizaram.
      merged = [...remote, ...local.filter((message) => !message.synced && !remoteKeys.has(toStableKey(message)))];
    }
  }

  if (filters?.clientId) {
    merged = merged.filter((message) => !message.clientId || message.clientId === filters.clientId || !isUuid(filters.clientId));
  }

  return merged
    .sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime())
    .slice(0, filters?.limit || 50);
}

export async function sendAdvisorClientMessage(input: SendMessageInput) {
  const check = checkMessageCompliance(`${input.subject} ${input.body}`);
  if (!check.ok) {
    return { message: null, persisted: false, error: check.warning };
  }
  if (check.flagged.length && !input.reviewedConfirmation) {
    return { message: null, persisted: false, error: 'Confirme a revisão do texto sinalizado antes de enviar.' };
  }

  const createdAt = now();
  const message: AdvisorClientMessage = {
    id: makeLocalId(),
    tenantId: input.tenantId,
    advisorId: input.advisorId,
    clientId: input.clientId,
    clientName: input.clientName,
    senderRole: input.senderRole,
    senderName: input.senderName,
    subject: input.subject.trim(),
    body: input.body.trim(),
    topic: input.topic,
    status: 'sent',
    createdAt,
    source: 'local',
    synced: false,
    institution: input.institution?.trim() || undefined,
    complianceFlags: check.flagged,
    reviewedConfirmation: Boolean(input.reviewedConfirmation && check.flagged.length),
  };

  const local = readLocalMessages();
  saveLocalMessages([message, ...local]);

  let persisted = false;
  let errorMessage: string | null = null;
  let savedMessage = message;

  if (isSupabaseConfigured && supabase) {
    const baseRow = {
      tenant_id: isUuid(input.tenantId) ? input.tenantId : null,
      advisor_id: isUuid(input.advisorId) ? input.advisorId : null,
      client_id: isUuid(input.clientId) ? input.clientId : null,
      sender_role: input.senderRole,
      subject: message.subject,
      body: message.body,
      topic: message.topic,
      status: message.status,
    };
    const auditRow = {
      ...baseRow,
      institution: message.institution || null,
      compliance_flags: message.complianceFlags || [],
      reviewed_confirmation: message.reviewedConfirmation || false,
    };

    const attempt = await supabase
      .from('advisor_client_messages')
      .insert(auditRow)
      .select('id,created_at,chain_seq,content_hash,prev_hash')
      .maybeSingle();
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    let data: any = attempt.data;
    let error = attempt.error;

    if (isMissingColumn(error)) {
      const legacy = await supabase
        .from('advisor_client_messages')
        .insert(baseRow)
        .select('id,created_at')
        .maybeSingle();
      data = legacy.data;
      error = legacy.error;
    }

    if (error) {
      errorMessage = error.message;
    } else {
      persisted = true;
      const row = data || {};
      savedMessage = {
        ...message,
        id: row.id || message.id,
        createdAt: row.created_at || message.createdAt,
        chainSeq: row.chain_seq ?? undefined,
        contentHash: row.content_hash || undefined,
        prevHash: row.prev_hash || undefined,
        source: 'supabase',
        synced: true,
      };
      const nextLocal = readLocalMessages().map((item) => item.id === message.id ? savedMessage : item);
      saveLocalMessages(nextLocal);
    }
  } else {
    errorMessage = 'Supabase frontend not configured';
  }

  createFollowUpAfterMessage(input, savedMessage);

  return { message: savedMessage, persisted, error: errorMessage };
}

/** Registra leitura pelo destinatário (uma única vez; o banco ignora repetições). */
export async function markMessageRead(messageId: string) {
  if (!isSupabaseConfigured || !supabase || !isUuid(messageId)) return false;
  const { error } = await supabase
    .from('advisor_client_messages')
    .update({ read_at: now() })
    .eq('id', messageId)
    .is('read_at', null);
  return !error;
}

/** Ciência do cliente: "li e entendi". Registrada com data e usuário pelo banco. */
export async function acknowledgeMessage(messageId: string) {
  if (!isSupabaseConfigured || !supabase || !isUuid(messageId)) {
    return { ok: false, error: 'Ciência disponível apenas com conta conectada ao escritório.' };
  }
  const { error } = await supabase
    .from('advisor_client_messages')
    .update({ acknowledged_at: now() })
    .eq('id', messageId);
  return { ok: !error, error: error?.message || null };
}

export function shortHash(hash?: string) {
  return hash ? `${hash.slice(0, 8)}…${hash.slice(-4)}` : '';
}
