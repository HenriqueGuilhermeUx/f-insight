import { Link } from 'react-router-dom';
import {
  ArrowRight,
  BadgeCheck,
  Building2,
  CheckCircle2,
  Fingerprint,
  Handshake,
  MessageCircle,
  ShieldCheck,
  Users,
} from 'lucide-react';
import { Layout } from '@/components/layout/Layout';

const CONTACT_EMAIL = 'contato@f-insight.org';

const included = [
  { icon: Fingerprint, text: 'Canal assessor–cliente com histórico auditável (selo de integridade, sem edição nem exclusão)' },
  { icon: ShieldCheck, text: 'Central de Compliance para o diretor responsável: sinalizações, ciência do cliente, exportação e dossiê' },
  { icon: Building2, text: 'Organização por corretora para quem atende em mais de uma instituição' },
  { icon: Users, text: 'Portal e app do cliente com a marca do escritório' },
  { icon: MessageCircle, text: 'Workspace do assessor: relatórios, conteúdos, acompanhamentos e atualizações programadas' },
];

const steps = [
  { title: 'Conversa de 30 minutos', text: 'Entendemos quantos assessores, quantas corretoras e como a comunicação com clientes é feita hoje.' },
  { title: 'Piloto de 30 dias', text: 'Implantação acompanhada com a sua marca, sem custo para escritórios do programa Fundadores.' },
  { title: 'Proposta sob medida', text: 'Valor mensal definido pelo número de assessores ativos. Sem fidelidade.' },
];

export default function Pricing() {
  return (
    <Layout>
      <section className="mb-8 rounded-3xl border border-emerald-500/20 bg-gradient-to-br from-emerald-500/15 via-slate-900/80 to-slate-950 p-6 lg:p-10">
        <span className="mb-4 inline-flex items-center gap-2 rounded-full border border-emerald-500/20 bg-emerald-500/10 px-3 py-1 text-xs font-bold text-emerald-300">
          <Handshake className="h-3.5 w-3.5" />
          Para assessores e escritórios de investimento
        </span>
        <h1 className="mb-4 max-w-5xl text-3xl font-black tracking-tight text-white lg:text-5xl">
          Comece com um piloto de 30 dias. Pague só se fizer sentido para o seu escritório.
        </h1>
        <p className="max-w-4xl text-lg leading-relaxed text-slate-300">
          O valor depende do tamanho da sua equipe, não de pacotes fechados. Os primeiros escritórios entram pelo programa
          <strong className="text-white"> Fundadores</strong>: piloto sem custo, implantação acompanhada e condição especial mantida enquanto forem clientes.
        </p>
        <div className="mt-6 flex flex-col gap-3 sm:flex-row">
          <Link to="/cadastro-escritorio" className="inline-flex items-center justify-center gap-2 rounded-xl bg-emerald-400 px-6 py-3 text-sm font-black text-slate-950 transition-colors hover:bg-emerald-300">
            Quero participar do piloto
            <ArrowRight className="h-4 w-4" />
          </Link>
          <a
            href={`mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent('Piloto F-Insight para escritório')}`}
            className="inline-flex items-center justify-center gap-2 rounded-xl border border-slate-700/60 bg-slate-950/60 px-6 py-3 text-sm font-bold text-white transition-colors hover:border-emerald-400/60"
          >
            Falar com a equipe
          </a>
        </div>
      </section>

      <section className="mb-8 grid grid-cols-1 gap-6 xl:grid-cols-[1.1fr_0.9fr]">
        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-4 text-2xl font-bold text-white">O que todo escritório recebe</h2>
          <div className="space-y-3">
            {included.map(({ icon: Icon, text }) => (
              <div key={text} className="flex items-start gap-3 rounded-2xl border border-slate-700/40 bg-slate-950/50 p-3">
                <Icon className="mt-0.5 h-5 w-5 shrink-0 text-emerald-300" />
                <span className="text-sm leading-relaxed text-slate-200">{text}</span>
              </div>
            ))}
          </div>
        </div>

        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-4 text-2xl font-bold text-white">Como funciona</h2>
          <div className="space-y-3">
            {steps.map((step, index) => (
              <div key={step.title} className="flex gap-3 rounded-2xl border border-slate-700/40 bg-slate-950/50 p-4">
                <span className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-emerald-400 text-sm font-black text-slate-950">{index + 1}</span>
                <div>
                  <p className="font-bold text-white">{step.title}</p>
                  <p className="text-sm text-slate-400">{step.text}</p>
                </div>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="mb-8 flex flex-col justify-between gap-5 rounded-3xl border border-cyan-500/20 bg-cyan-500/10 p-6 lg:flex-row lg:items-center lg:p-8">
        <div>
          <h2 className="mb-2 flex items-center gap-2 text-2xl font-bold text-white">
            <BadgeCheck className="h-6 w-6 text-cyan-300" />
            Programa Fundadores
          </h2>
          <ul className="space-y-1 text-sm text-slate-300">
            {[
              'Vagas limitadas para os primeiros escritórios',
              'Piloto de 30 dias sem custo e sem cartão',
              'Condição especial mantida enquanto o escritório for cliente',
              'Acesso direto ao time para sugerir funcionalidades',
            ].map((item) => (
              <li key={item} className="flex items-center gap-2"><CheckCircle2 className="h-4 w-4 text-cyan-300" /> {item}</li>
            ))}
          </ul>
        </div>
        <Link to="/cadastro-escritorio" className="inline-flex items-center justify-center gap-2 rounded-xl bg-cyan-400 px-6 py-3 text-sm font-black text-slate-950 transition-colors hover:bg-cyan-300">
          Garantir minha vaga
          <ArrowRight className="h-4 w-4" />
        </Link>
      </section>

      <section className="rounded-3xl border border-slate-700/40 bg-slate-900/60 p-6 text-sm text-slate-400">
        Investidor independente, sem escritório? Conheça o <Link to="/premium" className="font-bold text-amber-300 hover:text-amber-200">Premium individual</Link>.
        <span className="mt-2 block text-xs text-slate-500">
          O F-Insight é uma ferramenta de relacionamento e organização. Não é corretora, não faz custódia, não executa ordens
          e não emite recomendação de investimento. A Central de Compliance apoia os controles internos do escritório e não substitui a análise do diretor responsável.
        </span>
      </section>
    </Layout>
  );
}
