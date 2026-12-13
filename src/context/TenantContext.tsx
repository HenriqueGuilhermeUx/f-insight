import { createContext, ReactNode, useContext, useEffect, useMemo, useState } from 'react';
import API_ENDPOINTS from '@/config/api';
import { supabase } from '@/lib/supabase';
import { TenantBranding } from '@/types';

const STORAGE_KEY = 'f-insight-tenant-branding';

export const defaultTenant: TenantBranding = {
  tenantId: 'demo',
  tenantName: 'Escritório Demo',
  brandName: 'Escritório Demo Investimentos',
  logoDataUrl: '',
  primaryColor: '#22d3ee',
  secondaryColor: '#10b981',
  reportFooter: 'Relatório gerado pela plataforma F-Insight White Label.',
  disclosure: 'Material informativo. Não constitui recomendação individual de investimento.',
  subdomain: 'demo.f-insight.com.br',
};

interface TenantContextValue {
  tenant: TenantBranding;
  // requireServer: true na tela white-label (erro de gravação aparece para o
  // admin em vez de fingir que salvou). No cadastro do escritório é
  // best-effort, porque a marca inicial já nasce gravada pela RPC de criação
  // e a sessão pode ainda não carregar o tenant_id novo.
  saveTenant: (tenant: TenantBranding, options?: { requireServer?: boolean }) => Promise<void>;
  resetTenant: () => void;
  buildReportParams: () => URLSearchParams;
  openValuationReport: (ticker: string) => Promise<void>;
}

const TenantContext = createContext<TenantContextValue | undefined>(undefined);

function hexToHsl(hex: string) {
  const clean = hex.replace('#', '').trim();
  if (!/^[0-9a-fA-F]{6}$/.test(clean)) return '199 89% 55%';

  const r = parseInt(clean.slice(0, 2), 16) / 255;
  const g = parseInt(clean.slice(2, 4), 16) / 255;
  const b = parseInt(clean.slice(4, 6), 16) / 255;

  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  let h = 0;
  let s = 0;
  const l = (max + min) / 2;

  if (max !== min) {
    const d = max - min;
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    switch (max) {
      case r:
        h = (g - b) / d + (g < b ? 6 : 0);
        break;
      case g:
        h = (b - r) / d + 2;
        break;
      default:
        h = (r - g) / d + 4;
    }
    h /= 6;
  }

  return `${Math.round(h * 360)} ${Math.round(s * 100)}% ${Math.round(l * 100)}%`;
}

function applyTenantTheme(tenant: TenantBranding) {
  const root = document.documentElement;
  root.style.setProperty('--primary', hexToHsl(tenant.primaryColor));
  root.style.setProperty('--accent', hexToHsl(tenant.secondaryColor));
  root.style.setProperty('--ring', hexToHsl(tenant.primaryColor));
  root.style.setProperty('--tenant-primary-hex', tenant.primaryColor);
  root.style.setProperty('--tenant-secondary-hex', tenant.secondaryColor);
}

// localStorage é só cache de pintura/fallback offline. A fonte da verdade
// da marca é o banco (via API autenticada): o que está salvo no servidor
// sempre vence o cache local.
function loadStoredTenant() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    return JSON.parse(raw) as TenantBranding;
  } catch {
    return null;
  }
}

function cacheTenant(tenant: TenantBranding) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(tenant));
  } catch {
    // Cache cheio/indisponível não pode derrubar a tela.
  }
}

async function authenticatedHeaders(): Promise<Record<string, string>> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (!supabase) return headers;
  const { data } = await supabase.auth.getSession();
  const token = data.session?.access_token;
  if (token) headers.Authorization = `Bearer ${token}`;
  return headers;
}

export function TenantProvider({ children }: { children: ReactNode }) {
  const [tenant, setTenant] = useState<TenantBranding>(() => loadStoredTenant() || defaultTenant);

  useEffect(() => {
    applyTenantTheme(tenant);
  }, [tenant]);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const headers = await authenticatedHeaders();
        const response = await fetch(API_ENDPOINTS.tenants.current, { headers });
        if (!response.ok) return;
        const remoteTenant = await response.json().catch(() => null);
        if (!cancelled && remoteTenant?.tenantId && remoteTenant.tenantId !== 'demo') {
          const merged = { ...defaultTenant, ...remoteTenant };
          setTenant(merged);
          cacheTenant(merged);
        }
      } catch {
        // Sem API, segue com cache local/demo.
      }
    })();
    return () => {
      cancelled = true;
    };
  }, []);

  const value = useMemo<TenantContextValue>(() => ({
    tenant,
    async saveTenant(nextTenant, options) {
      const normalized = { ...defaultTenant, ...nextTenant, updatedAt: new Date().toISOString() };
      const headers = await authenticatedHeaders();

      let response: Response | null = null;
      try {
        response = await fetch(API_ENDPOINTS.tenants.current, {
          method: 'POST',
          headers,
          body: JSON.stringify(normalized),
        });
      } catch {
        response = null;
      }

      if (response?.ok) {
        const payload = await response.json().catch(() => null);
        const saved = payload?.tenant
          ? { ...defaultTenant, ...payload.tenant }
          : normalized;
        setTenant(saved);
        cacheTenant(saved);
        return;
      }

      if (options?.requireServer) {
        const payload = response ? await response.json().catch(() => null) : null;
        throw new Error(
          payload?.error
            ? `Não foi possível salvar a marca no servidor (${payload.error}).`
            : 'Não foi possível salvar a marca no servidor. Verifique a conexão e tente de novo.'
        );
      }

      // Best-effort (cadastro do escritório/demo): mantém a marca aplicada
      // localmente; a gravação definitiva acontece na tela white-label.
      setTenant(normalized);
      cacheTenant(normalized);
    },
    resetTenant() {
      localStorage.removeItem(STORAGE_KEY);
      setTenant(defaultTenant);
    },
    buildReportParams() {
      // A marca do PDF não vai mais por query string (era spoofável: qualquer
      // pessoa gerava relatório com a marca que quisesse). O servidor usa a
      // marca do escritório da sessão autenticada; sem sessão, sai neutro.
      // Mantido por compatibilidade com as telas que ainda montam a URL —
      // migrar esses pontos para openValuationReport.
      return new URLSearchParams();
    },
    async openValuationReport(ticker) {
      const url = API_ENDPOINTS.reports.valuation(ticker);
      try {
        const headers = await authenticatedHeaders();
        const response = await fetch(url, { headers });
        if (!response.ok) throw new Error(`Erro ${response.status}`);
        const blob = await response.blob();
        const objectUrl = URL.createObjectURL(blob);
        window.open(objectUrl, '_blank', 'noopener,noreferrer');
        window.setTimeout(() => URL.revokeObjectURL(objectUrl), 60000);
      } catch {
        // Fallback neutro, sem marca de escritório.
        window.open(url, '_blank', 'noopener,noreferrer');
      }
    },
  }), [tenant]);

  return (
    <TenantContext.Provider value={value}>
      {children}
    </TenantContext.Provider>
  );
}

export function useTenant() {
  const context = useContext(TenantContext);
  if (!context) {
    throw new Error('useTenant must be used inside TenantProvider');
  }
  return context;
}
