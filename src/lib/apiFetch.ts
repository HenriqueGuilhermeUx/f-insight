import API_ENDPOINTS from '@/config/api';

/**
 * A API roda no plano gratuito do Render, que "dorme" sem tráfego e leva de 20 a 60 segundos para acordar.
 * Enquanto acorda, a requisição falha (rede/CORS) ou volta uma página HTML de carregamento.
 * Este helper tenta de novo com intervalos crescentes até um limite, em vez de desistir na primeira falha.
 */

const DEFAULT_MAX_WAIT_MS = 75_000;
const RETRY_DELAYS_MS = [2_000, 3_000, 5_000, 8_000, 10_000, 12_000, 15_000, 20_000];

let wakePromise: Promise<void> | null = null;

function sleep(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

/** Dispara uma chamada leve para acordar a API o quanto antes (uma vez por carregamento da página). */
export function wakeApi() {
  if (!wakePromise) {
    wakePromise = fetch(`${API_ENDPOINTS.baseUrl}/health`, { cache: 'no-store' })
      .then(() => undefined)
      .catch(() => undefined);
  }
  return wakePromise;
}

export async function fetchJsonWithWake<T = unknown>(
  url: string,
  init?: RequestInit,
  options?: { maxWaitMs?: number; onRetry?: (attempt: number) => void },
): Promise<T> {
  const maxWaitMs = options?.maxWaitMs ?? DEFAULT_MAX_WAIT_MS;
  const startedAt = Date.now();
  let attempt = 0;
  let lastError: unknown = null;

  void wakeApi();

  while (true) {
    try {
      const response = await fetch(url, init);
      const contentType = response.headers.get('content-type') || '';
      if (response.ok && contentType.includes('application/json')) {
        return (await response.json()) as T;
      }
      // 4xx (exceto 408/429) é resposta definitiva da API: não adianta repetir.
      if (response.status >= 400 && response.status < 500 && response.status !== 408 && response.status !== 429) {
        throw Object.assign(new Error(`API respondeu ${response.status}`), { definitive: true });
      }
      lastError = new Error(`API indisponível (${response.status})`);
    } catch (error) {
      if ((error as { definitive?: boolean })?.definitive) throw error;
      lastError = error;
    }

    const delay = RETRY_DELAYS_MS[Math.min(attempt, RETRY_DELAYS_MS.length - 1)];
    if (Date.now() - startedAt + delay > maxWaitMs) break;
    attempt += 1;
    options?.onRetry?.(attempt);
    await sleep(delay);
  }

  throw lastError instanceof Error ? lastError : new Error('API indisponível');
}
