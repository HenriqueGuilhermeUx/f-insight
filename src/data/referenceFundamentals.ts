/**
 * Múltiplos de referência usados nas telas educativas (triagem de Graham e screener).
 * São dados estáticos, não atualizados em tempo real: a interface sempre exibe esse aviso.
 * Para atualizar, troque os valores e a data de revisão abaixo.
 */
export const REFERENCE_FUNDAMENTALS_LABEL = 'Múltiplos de referência (estáticos, revisar periodicamente)';

export interface ReferenceFundamentals {
  ticker: string;
  name: string;
  sector: string;
  /** Preço / lucro por ação. */
  pe: number;
  /** Preço / valor patrimonial por ação. */
  pb: number;
  /** Dividend yield dos últimos 12 meses, em %. */
  dy: number;
  /** Retorno sobre o patrimônio, em %. */
  roe: number;
}

export const REFERENCE_FUNDAMENTALS: ReferenceFundamentals[] = [
  { ticker: 'PETR4', name: 'Petrobras PN', sector: 'Petróleo e gás', pe: 5.2, pb: 0.85, dy: 12.5, roe: 18.5 },
  { ticker: 'VALE3', name: 'Vale ON', sector: 'Mineração', pe: 7.8, pb: 1.15, dy: 8.2, roe: 15.2 },
  { ticker: 'ITUB4', name: 'Itaú Unibanco PN', sector: 'Bancos', pe: 8.5, pb: 1.45, dy: 7.8, roe: 17.1 },
  { ticker: 'BBDC4', name: 'Bradesco PN', sector: 'Bancos', pe: 9.2, pb: 1.2, dy: 6.8, roe: 14.5 },
  { ticker: 'WEGE3', name: 'WEG ON', sector: 'Bens industriais', pe: 18.5, pb: 3.2, dy: 3.2, roe: 22.5 },
  { ticker: 'ABEV3', name: 'Ambev ON', sector: 'Bebidas', pe: 12.5, pb: 2.8, dy: 5.5, roe: 24.2 },
  { ticker: 'EQTL3', name: 'Equatorial ON', sector: 'Energia elétrica', pe: 11.5, pb: 2.1, dy: 5.2, roe: 19.5 },
  { ticker: 'RENT3', name: 'Localiza ON', sector: 'Aluguel de carros', pe: 14.8, pb: 3.5, dy: 4.1, roe: 28.5 },
];
