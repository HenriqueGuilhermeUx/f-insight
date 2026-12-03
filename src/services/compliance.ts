import { supabase, isSupabaseConfigured } from '@/lib/supabase';
import { isUuid, topicLabels, type AdvisorClientMessage } from '@/services/advisorClientMessages';

export interface ChainVerification {
  total: number;
  broken: number;
  firstBrokenId: string | null;
  lastHash: string | null;
  verifiedAt: string;
}

export interface ComplianceEvent {
  id: number;
  eventType: string;
  clientId?: string;
  messageId?: string;
  details: Record<string, unknown>;
  createdAt: string;
}

export interface DirectorInfo {
  name: string;
  email: string;
}

const DAY = 24 * 60 * 60 * 1000;

export const eventLabels: Record<string, string> = {
  message_sent: 'Mensagem enviada',
  message_read: 'Mensagem lida',
  message_acknowledged: 'Ciência do cliente',
  history_exported: 'Histórico exportado',
  chain_verified: 'Integridade verificada',
};

function connected(tenantId?: string) {
  return Boolean(isSupabaseConfigured && supabase && isUuid(tenantId));
}

export async function verifyMessageChain(tenantId?: string): Promise<{ result: ChainVerification | null; error: string | null }> {
  if (!connected(tenantId)) return { result: null, error: 'Conecte a conta do escritório para verificar o histórico.' };
  const { data, error } = await supabase!.rpc('finsight_compliance_verify_chain', { p_tenant_id: tenantId });
  if (error) return { result: null, error: error.message };
  const row = Array.isArray(data) ? data[0] : data;
  return {
    result: {
      total: Number(row?.total || 0),
      broken: Number(row?.broken || 0),
      firstBrokenId: row?.first_broken_id || null,
      lastHash: row?.last_hash || null,
      verifiedAt: row?.verified_at || new Date().toISOString(),
    },
    error: null,
  };
}

export async function logHistoryExport(tenantId: string | undefined, clientId: string | undefined, count: number, period: string) {
  if (!connected(tenantId)) return;
  await supabase!.rpc('finsight_compliance_log_export', {
    p_tenant_id: tenantId,
    p_client_id: isUuid(clientId) ? clientId : null,
    p_message_count: count,
    p_period: period,
  });
}

export async function loadComplianceEvents(tenantId?: string, limit = 20): Promise<ComplianceEvent[]> {
  if (!connected(tenantId)) return [];
  const { data, error } = await supabase!
    .from('finsight_compliance_events')
    .select('id,event_type,client_id,message_id,details,created_at')
    .eq('tenant_id', tenantId)
    .order('created_at', { ascending: false })
    .limit(limit);
  if (error || !Array.isArray(data)) return [];
  return data.map((row) => ({
    id: Number(row.id),
    eventType: String(row.event_type),
    clientId: row.client_id || undefined,
    messageId: row.message_id || undefined,
    details: (row.details || {}) as Record<string, unknown>,
    createdAt: String(row.created_at),
  }));
}

export async function loadDirector(tenantId?: string): Promise<DirectorInfo | null> {
  if (!connected(tenantId)) return null;
  const { data, error } = await supabase!
    .from('finsight_tenants')
    .select('responsible_director_name,responsible_director_email')
    .eq('id', tenantId)
    .maybeSingle();
  if (error || !data) return null;
  return { name: data.responsible_director_name || '', email: data.responsible_director_email || '' };
}

export async function saveDirector(tenantId: string | undefined, director: DirectorInfo) {
  if (!connected(tenantId)) return { ok: false, error: 'Conecte a conta do escritório para salvar.' };
  const { error } = await supabase!
    .from('finsight_tenants')
    .update({
      responsible_director_name: director.name.trim().slice(0, 120) || null,
      responsible_director_email: director.email.trim().slice(0, 160) || null,
    })
    .eq('id', tenantId);
  return { ok: !error, error: error?.message || null };
}

export async function loadClientInstitutions(tenantId?: string): Promise<Record<string, string[]>> {
  if (!connected(tenantId)) return {};
  const { data, error } = await supabase!
    .from('finsight_client_profiles')
    .select('id,institutions')
    .eq('tenant_id', tenantId);
  if (error || !Array.isArray(data)) return {};
  return Object.fromEntries(data.map((row) => [String(row.id), Array.isArray(row.institutions) ? row.institutions : []]));
}

export async function saveClientInstitutions(clientId: string, institutions: string[]) {
  if (!isSupabaseConfigured || !supabase || !isUuid(clientId)) return { ok: false, error: 'Cliente ainda não sincronizado com o escritório.' };
  const clean = Array.from(new Set(institutions.map((item) => item.trim()).filter(Boolean))).slice(0, 10);
  const { error } = await supabase.from('finsight_client_profiles').update({ institutions: clean }).eq('id', clientId);
  return { ok: !error, error: error?.message || null };
}

export interface ComplianceSummary {
  total: number;
  flagged: AdvisorClientMessage[];
  awaitingAcknowledgement: AdvisorClientMessage[];
  unreadOverAWeek: AdvisorClientMessage[];
  unansweredClientQuestions: AdvisorClientMessage[];
  lastContactByClient: Record<string, string>;
}

export function summarizeMessages(messages: AdvisorClientMessage[], now = Date.now()): ComplianceSummary {
  const fromStaff = messages.filter((message) => message.senderRole !== 'client');
  const lastContactByClient: Record<string, string> = {};
  for (const message of messages) {
    if (!message.clientId) continue;
    const current = lastContactByClient[message.clientId];
    if (!current || new Date(message.createdAt) > new Date(current)) lastContactByClient[message.clientId] = message.createdAt;
  }

  // Dúvida do cliente sem nenhuma mensagem da equipe depois dela.
  const unansweredClientQuestions = messages.filter((message) => {
    if (message.senderRole !== 'client') return false;
    return !fromStaff.some((reply) => reply.clientId === message.clientId && new Date(reply.createdAt) > new Date(message.createdAt));
  });

  return {
    total: messages.length,
    flagged: messages.filter((message) => (message.complianceFlags || []).length > 0),
    awaitingAcknowledgement: fromStaff.filter((message) => message.source === 'supabase' && !message.acknowledgedAt),
    unreadOverAWeek: fromStaff.filter((message) => !message.readAt && now - new Date(message.createdAt).getTime() > 7 * DAY),
    unansweredClientQuestions,
    lastContactByClient,
  };
}

function csvCell(value: unknown) {
  const text = value === undefined || value === null ? '' : String(value);
  // Evita que planilhas interpretem o conteúdo como fórmula.
  const safe = /^[=+\-@\t\r]/.test(text) ? `'${text}` : text;
  return `"${safe.replace(/"/g, '""')}"`;
}

export function buildHistoryCsv(messages: AdvisorClientMessage[], clientNames: Record<string, string>) {
  const header = [
    'registro', 'data_utc', 'remetente', 'cliente', 'instituicao', 'tema', 'assunto', 'mensagem',
    'sinalizacoes', 'revisado_pelo_remetente', 'lida_em', 'ciencia_em', 'hash', 'hash_anterior',
  ];
  const rows = [...messages]
    .sort((a, b) => (a.chainSeq ?? 0) - (b.chainSeq ?? 0) || new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime())
    .map((message) => [
      message.chainSeq ?? '',
      new Date(message.createdAt).toISOString(),
      message.senderRole === 'client' ? 'Cliente' : message.senderRole === 'admin' ? 'Escritório' : 'Assessor',
      (message.clientId && clientNames[message.clientId]) || message.clientName || '',
      message.institution || '',
      topicLabels[message.topic] || message.topic,
      message.subject,
      message.body,
      (message.complianceFlags || []).join(' '),
      message.reviewedConfirmation ? 'sim' : '',
      message.readAt || '',
      message.acknowledgedAt || '',
      message.contentHash || '',
      message.prevHash || '',
    ].map(csvCell).join(','));
  // BOM para o Excel abrir acentos corretamente.
  return `﻿${header.join(',')}\n${rows.join('\n')}\n`;
}

export function downloadText(filename: string, content: string, type = 'text/csv;charset=utf-8') {
  const blob = new Blob([content], { type });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = filename;
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function escapeHtml(text: string) {
  return text.replace(/[&<>"']/g, (char) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char] as string));
}

/** Dossiê imprimível (salvar como PDF pelo navegador). */
export function openPrintableDossier(options: {
  officeName: string;
  directorName?: string;
  clientName: string;
  period: string;
  messages: AdvisorClientMessage[];
}) {
  const rows = [...options.messages]
    .sort((a, b) => new Date(a.createdAt).getTime() - new Date(b.createdAt).getTime())
    .map((message) => `
      <tr>
        <td>${message.chainSeq ?? '—'}</td>
        <td>${escapeHtml(new Date(message.createdAt).toLocaleString('pt-BR'))}</td>
        <td>${message.senderRole === 'client' ? 'Cliente' : 'Escritório'}</td>
        <td>${escapeHtml(message.institution || '—')}</td>
        <td><strong>${escapeHtml(message.subject)}</strong><br/>${escapeHtml(message.body).replace(/\n/g, '<br/>')}</td>
        <td>${message.acknowledgedAt ? `Ciência ${escapeHtml(new Date(message.acknowledgedAt).toLocaleString('pt-BR'))}` : message.readAt ? 'Lida' : '—'}</td>
        <td class="hash">${escapeHtml(message.contentHash || '—')}</td>
      </tr>`)
    .join('');

  const html = `<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"/>
<title>Dossiê de comunicação — ${escapeHtml(options.clientName)}</title>
<style>
  body{font-family:Arial,Helvetica,sans-serif;color:#0f172a;margin:32px;font-size:12px}
  h1{font-size:20px;margin:0 0 4px} .meta{color:#475569;margin-bottom:16px}
  table{width:100%;border-collapse:collapse} th,td{border:1px solid #cbd5e1;padding:6px;vertical-align:top;text-align:left}
  th{background:#f1f5f9} .hash{font-family:monospace;font-size:9px;word-break:break-all;max-width:160px}
  .note{margin-top:16px;color:#64748b;font-size:10px}
</style></head><body>
<h1>Dossiê de comunicação assessor–cliente</h1>
<div class="meta">Escritório: <strong>${escapeHtml(options.officeName)}</strong>
${options.directorName ? ` · Diretor responsável: <strong>${escapeHtml(options.directorName)}</strong>` : ''}
<br/>Cliente: <strong>${escapeHtml(options.clientName)}</strong> · Período: ${escapeHtml(options.period)} · Gerado em ${escapeHtml(new Date().toLocaleString('pt-BR'))}</div>
<table><thead><tr><th>Nº</th><th>Data</th><th>Remetente</th><th>Instituição</th><th>Conteúdo</th><th>Leitura/ciência</th><th>Selo SHA-256</th></tr></thead>
<tbody>${rows || '<tr><td colspan="7">Nenhuma mensagem no período.</td></tr>'}</tbody></table>
<p class="note">Cada mensagem é encadeada à anterior por um selo SHA-256 gerado no servidor do F-Insight. A verificação de integridade pode ser feita na Central de Compliance. Este documento apoia os controles internos do escritório e não substitui a análise do diretor responsável.</p>
<script>window.onload=function(){window.print()}</script>
</body></html>`;

  const popup = window.open('', '_blank');
  if (!popup) return false;
  popup.document.open();
  popup.document.write(html);
  popup.document.close();
  return true;
}
