import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import {
  AlertTriangle,
  BarChart3,
  Calculator,
  CheckCircle2,
  ChevronRight,
  Filter,
  Info,
  LineChart,
  Send,
  Shield,
  TrendingUp,
  XCircle,
} from 'lucide-react';
import { Layout } from '@/components/layout/Layout';
import { useAuth } from '@/context/AuthContext';
import { REFERENCE_FUNDAMENTALS, REFERENCE_FUNDAMENTALS_LABEL } from '@/data/referenceFundamentals';
import { educationalMessage, screenGraham, type GrahamScreen } from '@/lib/graham';
import { fetchLiveAssetSnapshots } from '@/services/liveMarket';

interface LivePrice {
  price: number;
  changePercent: number;
  fetchedAt: string | null;
}

const tools = [
  { title: 'Graham & Valor', description: 'Estude margem de segurança e critérios de valor', icon: Calculator, to: '/graham-valor' },
  { title: 'Screener de ações', description: 'Filtre por P/L, P/VP, dividendos e ROE', icon: Filter, to: '/screener-acoes' },
  { title: 'Backtesting', description: 'Teste hipóteses com dados históricos', icon: LineChart, to: '/backtesting' },
  { title: 'Radar de mercado', description: 'Cotações e variações acompanhadas', icon: TrendingUp, to: '/radar' },
];

const fmtPercent = (value: number) => `${value >= 0 ? '+' : ''}${value.toLocaleString('pt-BR', { maximumFractionDigits: 1 })}%`;

function ScreenCard({ screen, live, canShare, onShare }: { screen: GrahamScreen; live?: LivePrice; canShare: boolean; onShare: () => void }) {
  const { asset } = screen;
  return (
    <article className="flex flex-col rounded-2xl border border-slate-700/40 bg-slate-800/40 p-4">
      <div className="mb-3 flex items-start justify-between gap-3">
        <div>
          <Link to={`/ativo/${asset.ticker}`} className="font-mono text-lg font-bold text-cyan-400 hover:text-cyan-300">{asset.ticker}</Link>
          <p className="text-xs text-slate-400">{asset.name} · {asset.sector}</p>
          {live && live.price > 0 && (
            <p className="mt-1 text-xs text-slate-300">
              Preço atual R$ {live.price.toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}
              <span className={live.changePercent >= 0 ? ' text-emerald-400' : ' text-rose-400'}> {fmtPercent(live.changePercent)}</span>
            </p>
          )}
        </div>
        <div className="text-right">
          <p className="text-2xl font-black text-white">{screen.passedCount}<span className="text-sm text-slate-500">/5</span></p>
          <p className="text-[10px] uppercase tracking-wide text-slate-500">critérios</p>
        </div>
      </div>

      <ul className="mb-3 space-y-1.5">
        {screen.criteria.map((criterion) => (
          <li key={criterion.id} className="flex items-center justify-between gap-2 text-xs">
            <span className="flex items-center gap-1.5 text-slate-300">
              {criterion.passed ? <CheckCircle2 className="h-3.5 w-3.5 text-emerald-400" /> : <XCircle className="h-3.5 w-3.5 text-slate-500" />}
              <span title={criterion.rule}>{criterion.label}</span>
            </span>
            <span className="font-mono text-slate-200">{criterion.value}</span>
          </li>
        ))}
      </ul>

      {screen.grahamGapPercent !== null && (
        <p className="mb-2 text-xs text-slate-400">
          Distância do limite de Graham: <strong className={screen.grahamGapPercent >= 0 ? 'text-emerald-300' : 'text-amber-300'}>{fmtPercent(screen.grahamGapPercent)}</strong>
        </p>
      )}

      {screen.caveats.length > 0 && (
        <div className="mb-3 rounded-xl border border-amber-500/20 bg-amber-500/10 p-2 text-[11px] leading-relaxed text-amber-100">
          {screen.caveats.map((caveat) => (
            <p key={caveat} className="flex gap-1.5"><AlertTriangle className="mt-0.5 h-3 w-3 shrink-0" /> {caveat}</p>
          ))}
        </div>
      )}

      {canShare && (
        <button
          onClick={onShare}
          className="mt-auto inline-flex items-center justify-center gap-2 rounded-xl border border-emerald-500/30 px-3 py-2 text-xs font-bold text-emerald-200 hover:border-emerald-300"
        >
          <Send className="h-3.5 w-3.5" /> Enviar leitura educativa ao cliente
        </button>
      )}
    </article>
  );
}

export default function Analyses() {
  const { user } = useAuth();
  const navigate = useNavigate();
  const canShare = user?.role === 'admin' || user?.role === 'advisor';
  const [prices, setPrices] = useState<Record<string, LivePrice>>({});
  const [priceSource, setPriceSource] = useState<{ source: string; updatedAt: string | null } | null>(null);
  const [sortBy, setSortBy] = useState<'criteria' | 'gap' | 'ticker'>('criteria');

  const screens = useMemo(() => {
    const list = REFERENCE_FUNDAMENTALS.map(screenGraham);
    return list.sort((a, b) => {
      if (sortBy === 'ticker') return a.asset.ticker.localeCompare(b.asset.ticker);
      if (sortBy === 'gap') return (b.grahamGapPercent ?? -Infinity) - (a.grahamGapPercent ?? -Infinity);
      return b.passedCount - a.passedCount || (b.grahamGapPercent ?? 0) - (a.grahamGapPercent ?? 0);
    });
  }, [sortBy]);

  useEffect(() => {
    let active = true;
    fetchLiveAssetSnapshots(REFERENCE_FUNDAMENTALS.map((item) => item.ticker))
      .then((result) => {
        if (!active) return;
        const map: Record<string, LivePrice> = {};
        for (const snapshot of result.snapshots) {
          if (!snapshot.dataAvailable) continue;
          map[snapshot.asset.ticker.toUpperCase()] = {
            price: snapshot.asset.price,
            changePercent: snapshot.asset.changePercent,
            fetchedAt: snapshot.fetchedAt,
          };
        }
        setPrices(map);
        setPriceSource({ source: result.source, updatedAt: result.updatedAt });
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, []);

  function shareWithClient(screen: GrahamScreen) {
    const params = new URLSearchParams({
      topic: 'education',
      subject: `Leitura educativa: ${screen.asset.ticker} pelos critérios de Graham`,
      body: educationalMessage(screen),
    });
    navigate(`/admin/contato?${params.toString()}`);
  }

  return (
    <Layout>
      <section className="mb-8 rounded-3xl border border-cyan-500/20 bg-gradient-to-br from-cyan-500/10 via-slate-900/80 to-slate-950 p-6 lg:p-8">
        <span className="mb-3 inline-flex items-center gap-2 rounded-full border border-emerald-500/20 bg-emerald-500/10 px-3 py-1 text-xs font-bold text-emerald-300">
          <Shield className="h-3.5 w-3.5" /> Análise educativa
        </span>
        <h1 className="flex items-center gap-3 text-2xl font-bold text-white lg:text-4xl">
          <BarChart3 className="h-7 w-7 text-cyan-400" />
          Triagem pelos critérios de Graham
        </h1>
        <p className="mt-3 max-w-4xl text-slate-300">
          Cada ação é avaliada critério a critério, com os números à vista e os pontos de atenção do setor.
          Não é ranking de compra: é um ponto de partida para estudo e conversa com o seu assessor.
        </p>
      </section>

      <section className="mb-8 grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4">
        {tools.map(({ title, description, icon: Icon, to }) => (
          <Link key={to} to={to} className="group flex items-center gap-3 rounded-2xl border border-slate-700/40 bg-slate-800/40 p-4 hover:border-cyan-500/40">
            <Icon className="h-6 w-6 shrink-0 text-cyan-300" />
            <div className="flex-1">
              <p className="font-bold text-white group-hover:text-cyan-200">{title}</p>
              <p className="text-xs text-slate-400">{description}</p>
            </div>
            <ChevronRight className="h-4 w-4 text-slate-500" />
          </Link>
        ))}
      </section>

      <section className="mb-4 flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <h2 className="text-xl font-bold text-white">Ações acompanhadas</h2>
          <p className="text-xs text-slate-500">
            {REFERENCE_FUNDAMENTALS_LABEL}.
            {priceSource?.updatedAt ? ` Preços: ${priceSource.source}, atualizados em ${new Date(priceSource.updatedAt).toLocaleString('pt-BR')}.` : ' Preços ao vivo indisponíveis no momento.'}
          </p>
        </div>
        <label className="text-sm text-slate-300">
          Ordenar por{' '}
          <select value={sortBy} onChange={(event) => setSortBy(event.target.value as typeof sortBy)} className="rounded-lg border border-slate-700/50 bg-slate-950/70 px-2 py-1 text-white">
            <option value="criteria">Critérios atendidos</option>
            <option value="gap">Distância do limite de Graham</option>
            <option value="ticker">Código</option>
          </select>
        </label>
      </section>

      <section className="mb-8 grid grid-cols-1 gap-4 md:grid-cols-2 xl:grid-cols-4">
        {screens.map((screen) => (
          <ScreenCard
            key={screen.asset.ticker}
            screen={screen}
            live={prices[screen.asset.ticker]}
            canShare={canShare}
            onShare={() => shareWithClient(screen)}
          />
        ))}
      </section>

      <section className="mb-8 rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
        <h2 className="mb-3 flex items-center gap-2 text-xl font-bold text-white"><Info className="h-5 w-5 text-cyan-300" /> Como ler esta triagem</h2>
        <div className="grid grid-cols-1 gap-4 text-sm leading-relaxed text-slate-300 md:grid-cols-2">
          <div>
            <p className="mb-2 font-semibold text-white">Os cinco critérios</p>
            <ul className="space-y-1 text-slate-400">
              <li>• P/L entre 0 e 15: preço moderado em relação ao lucro.</li>
              <li>• P/VP até 1,5: preço moderado em relação ao patrimônio.</li>
              <li>• P/L × P/VP até 22,5: o limite combinado proposto por Graham.</li>
              <li>• Dividend yield acima de zero: a empresa distribui resultados.</li>
              <li>• ROE de pelo menos 10%: o patrimônio gera retorno.</li>
            </ul>
          </div>
          <div>
            <p className="mb-2 font-semibold text-white">Limites desta leitura</p>
            <ul className="space-y-1 text-slate-400">
              <li>• A distância do limite de Graham é √(22,5 ÷ (P/L × P/VP)) − 1, calculada só com os múltiplos.</li>
              <li>• Os múltiplos são de referência e não acompanham o preço em tempo real.</li>
              <li>• Graham também olhava histórico de lucros e dividendos, endividamento e porte, que não estão aqui.</li>
              <li>• Bancos e empresas de commodities pedem leitura própria (avisos em cada cartão).</li>
            </ul>
          </div>
        </div>
        <p className="mt-4 text-xs text-slate-500">
          Conteúdo informativo e educacional. Não constitui recomendação de compra ou venda nem análise individualizada.
        </p>
      </section>
    </Layout>
  );
}
