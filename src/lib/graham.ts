import type { ReferenceFundamentals } from '@/data/referenceFundamentals';

/**
 * Triagem educativa inspirada nos critérios defensivos de Benjamin Graham.
 * Não é recomendação: mostra, critério a critério, o que os números dizem e onde estão os limites.
 */

export interface GrahamCriterion {
  id: 'pe' | 'pb' | 'product' | 'dividends' | 'roe';
  label: string;
  rule: string;
  passed: boolean;
  value: string;
}

export interface GrahamScreen {
  asset: ReferenceFundamentals;
  criteria: GrahamCriterion[];
  passedCount: number;
  /**
   * Distância até o limite de Graham (P/L × P/VP ≤ 22,5), em %.
   * Equivale a √(22,5 / (P/L × P/VP)) − 1: positivo = múltiplos abaixo do limite.
   */
  grahamGapPercent: number | null;
  /** Avisos de leitura (ex.: setores em que P/VP e lucro se comportam de forma diferente). */
  caveats: string[];
}

const fmt = (value: number, digits = 1) => value.toLocaleString('pt-BR', { minimumFractionDigits: digits, maximumFractionDigits: digits });

export function grahamGapPercent(pe: number, pb: number) {
  if (!(pe > 0) || !(pb > 0)) return null;
  return (Math.sqrt(22.5 / (pe * pb)) - 1) * 100;
}

export function screenGraham(asset: ReferenceFundamentals): GrahamScreen {
  const product = asset.pe * asset.pb;
  const criteria: GrahamCriterion[] = [
    { id: 'pe', label: 'Preço/lucro moderado', rule: 'P/L entre 0 e 15', passed: asset.pe > 0 && asset.pe <= 15, value: `${fmt(asset.pe)}x` },
    { id: 'pb', label: 'Preço/patrimônio moderado', rule: 'P/VP até 1,5', passed: asset.pb > 0 && asset.pb <= 1.5, value: `${fmt(asset.pb, 2)}x` },
    { id: 'product', label: 'Limite combinado de Graham', rule: 'P/L × P/VP até 22,5', passed: asset.pe > 0 && asset.pb > 0 && product <= 22.5, value: fmt(product) },
    { id: 'dividends', label: 'Pagamento de dividendos', rule: 'Dividend yield acima de zero', passed: asset.dy > 0, value: `${fmt(asset.dy)}%` },
    { id: 'roe', label: 'Rentabilidade do patrimônio', rule: 'ROE de pelo menos 10%', passed: asset.roe >= 10, value: `${fmt(asset.roe)}%` },
  ];

  const caveats: string[] = [];
  if (/banco/i.test(asset.sector)) caveats.push('Bancos têm estrutura de balanço própria: P/VP e lucro não se comparam diretamente com empresas não financeiras.');
  if (/petróleo|mineração/i.test(asset.sector)) caveats.push('Empresas de commodities têm lucro cíclico: P/L baixo pode refletir um pico de preços, não uma pechincha.');
  if (asset.dy >= 10) caveats.push('Dividend yield muito alto pode incluir pagamentos extraordinários que não se repetem.');

  return {
    asset,
    criteria,
    passedCount: criteria.filter((item) => item.passed).length,
    grahamGapPercent: grahamGapPercent(asset.pe, asset.pb),
    caveats,
  };
}

/** Texto educativo para enviar ao cliente pelo canal registrado (sem recomendação). */
export function educationalMessage(screen: GrahamScreen) {
  const { asset } = screen;
  const lines = screen.criteria.map((item) => `• ${item.label} (${item.rule}): ${item.value} — ${item.passed ? 'atende' : 'não atende'}`);
  return [
    `Olá! Para apoiar nossa próxima conversa, preparei uma leitura educativa de ${asset.ticker} (${asset.name}) pelos critérios clássicos de Benjamin Graham:`,
    '',
    ...lines,
    '',
    ...(screen.caveats.length ? ['Pontos de atenção:', ...screen.caveats.map((item) => `• ${item}`), ''] : []),
    'Os números são múltiplos de referência e servem para estudo. Este material é informativo e não constitui recomendação de investimento; qualquer decisão deve considerar seu perfil e objetivos. Se quiser, marcamos uma conversa.',
  ].join('\n');
}
