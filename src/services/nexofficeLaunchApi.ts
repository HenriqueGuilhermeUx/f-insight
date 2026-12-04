import { supabase } from '@/lib/supabase';

const API_URL = (import.meta.env.VITE_API_URL || 'https://f-insight-api.onrender.com').replace(/\/$/, '');

export type NexOfficeLaunch = { url: string; expiresAt: string | null; created: boolean; pack: string | null };

/** Opens the office routine (NexOffice, pack Assessoria) with a one-time handoff link. */
export async function launchNexOffice(businessName?: string): Promise<NexOfficeLaunch> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (supabase) {
    const { data } = await supabase.auth.getSession();
    const token = data.session?.access_token;
    if (token) headers.Authorization = `Bearer ${token}`;
  }
  const response = await fetch(`${API_URL}/api/nexoffice/launch`, {
    method: 'POST',
    headers,
    body: JSON.stringify(businessName ? { businessName } : {}),
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok || !payload?.url) throw new Error(payload?.message || 'Não foi possível abrir a gestão agora.');
  return payload as NexOfficeLaunch;
}
