import { Link } from 'react-router-dom';
import {
  ArrowRight,
  BarChart3,
  Building2,
  CheckCircle2,
  ClipboardList,
  Fingerprint,
  Landmark,
  ShieldCheck,
  Sparkles,
} from 'lucide-react';
import { Layout } from '@/components/layout/Layout';

const modules = [
  {
    title: 'Histórico auditável',
    text: 'Cada mensagem ao cliente recebe data, autor e selo de integridade. Ninguém edita nem apaga, e o cliente confirma a leitura com um toque.',
    icon: Fingerprint,
  },
  {
    title: 'Central de Compliance',
    text: 'Painel do diretor responsável: mensagens sinalizadas, clientes sem contato, dúvidas sem resposta, exportação e dossiê por cliente.',
    icon: ShieldCheck,
  },
  {
    title: 'Neutro entre corretoras',
    text: 'Para o assessor que atende em mais de uma instituição: o histórico e os clientes ficam organizados por corretora, numa ferramenta que não pertence a nenhuma delas.',
    icon: Landmark,
  },
  {
    title: 'Portal e app com a sua marca',
    text: 'Relatórios, conteúdos educativos, cenário macro e comunicação recorrente para manter o cliente próximo do escritório.',
    icon: Building2,
  },
];

const checklist = [
  'Fim da exclusividade: o assessor pode atuar em mais de uma corretora',
  'Diretor responsável pelos controles internos do escritório',
  'Comunicação com o cliente precisa ser organizada e demonstrável',
  'Linguagem de recomendação e promessa de resultado é risco regulatório',
  'Clientes sem contato e dúvidas sem resposta viram reclamação',
];

export default function AdvisorsOffices() {
  return (
    <Layout>
      <section className="mb-8 rounded-[2rem] border border-emerald-500/20 bg-gradient-to-br from-emerald-500/15 via-slate-900 to-slate-950 p-6 lg:p-10">
        <div className="grid grid-cols-1 gap-8 xl:grid-cols-[1.05fr_0.95fr] xl:items-center">
          <div>
            <span className="mb-5 inline-flex items-center gap-2 rounded-full border border-emerald-500/20 bg-emerald-500/10 px-3 py-1 text-xs font-black uppercase tracking-[0.16em] text-emerald-300">
              <Sparkles className="h-3.5 w-3.5" />
              Feito para a assessoria depois da CVM 178
            </span>
            <h1 className="max-w-5xl text-4xl font-black leading-tight tracking-tight text-white lg:text-6xl">
              Relacionamento com o cliente que o seu diretor responsável consegue demonstrar.
            </h1>
            <p className="mt-5 max-w-4xl text-lg leading-relaxed text-slate-300">
              Canal assessor–cliente com histórico auditável, Central de Compliance e portal com a marca do escritório,
              em uma ferramenta neutra para quem atende por mais de uma corretora.
            </p>
            <div className="mt-7 flex flex-col gap-3 sm:flex-row">
              <Link to="/demo" className="inline-flex items-center justify-center gap-2 rounded-xl bg-emerald-400 px-6 py-3 text-sm font-black text-slate-950 transition-colors hover:bg-emerald-300">
                Ver demo comercial
                <ArrowRight className="h-4 w-4" />
              </Link>
              <Link to="/precos" className="inline-flex items-center justify-center gap-2 rounded-xl border border-slate-700/60 bg-slate-950/60 px-6 py-3 text-sm font-bold text-white transition-colors hover:border-emerald-400/60">
                Piloto de 30 dias
              </Link>
              <Link to="/login" className="inline-flex items-center justify-center gap-2 rounded-xl border border-cyan-500/30 bg-cyan-500/10 px-6 py-3 text-sm font-bold text-cyan-200 transition-colors hover:border-cyan-400/60">
                Área Logada
              </Link>
            </div>
          </div>

          <div className="rounded-[2rem] border border-slate-700/50 bg-slate-950/60 p-5 lg:p-6">
            <h2 className="mb-4 flex items-center gap-2 text-2xl font-black text-white">
              <ShieldCheck className="h-6 w-6 text-emerald-300" />
              O que mudou para os escritórios
            </h2>
            <div className="space-y-3">
              {checklist.map((item) => (
                <div key={item} className="flex items-start gap-3 rounded-2xl border border-slate-700/50 bg-slate-900/70 p-3">
                  <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0 text-emerald-300" />
                  <span className="text-sm leading-relaxed text-slate-200">{item}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>

      <section className="mb-8 grid grid-cols-1 gap-4 lg:grid-cols-4">
        {modules.map((item) => {
          const Icon = item.icon;
          return (
            <div key={item.title} className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
              <div className="mb-5 flex h-12 w-12 items-center justify-center rounded-2xl bg-emerald-400/10">
                <Icon className="h-6 w-6 text-emerald-300" />
              </div>
              <h3 className="mb-3 text-xl font-black text-white">{item.title}</h3>
              <p className="text-sm leading-relaxed text-slate-400">{item.text}</p>
            </div>
          );
        })}
      </section>

      <section className="mb-8 grid grid-cols-1 gap-6 xl:grid-cols-[0.9fr_1.1fr]">
        <div className="rounded-3xl border border-cyan-500/20 bg-cyan-500/10 p-6">
          <BarChart3 className="mb-4 h-7 w-7 text-cyan-300" />
          <h2 className="mb-3 text-3xl font-black text-white">Menos WhatsApp solto, mais histórico organizado.</h2>
          <p className="leading-relaxed text-slate-300">
            O assessor continua falando com o cliente do jeito que ele gosta, mas os comunicados importantes, relatórios e respostas
            ficam registrados no F-Insight, com ciência do cliente e verificação antes do envio.
          </p>
        </div>
        <div className="rounded-3xl border border-slate-700/40 bg-slate-800/40 p-6">
          <h2 className="mb-4 text-2xl font-black text-white">Fluxo ideal</h2>
          <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
            {[
              'Assessor escreve; o F-Insight verifica a linguagem antes do envio',
              'Mensagem entra no histórico com selo de integridade e corretora relacionada',
              'Cliente lê no portal ou app e confirma a ciência com um toque',
              'Diretor responsável acompanha, verifica e exporta tudo na Central de Compliance',
            ].map((step, index) => (
              <div key={step} className="rounded-2xl border border-slate-700/40 bg-slate-950/50 p-4">
                <span className="mb-3 inline-flex h-8 w-8 items-center justify-center rounded-full bg-emerald-400 text-sm font-black text-slate-950">{index + 1}</span>
                <p className="text-sm leading-relaxed text-slate-300">{step}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="flex flex-col gap-5 rounded-3xl border border-emerald-500/20 bg-emerald-500/10 p-6 lg:flex-row lg:items-center lg:justify-between lg:p-8">
        <div>
          <h2 className="mb-2 flex items-center gap-2 text-3xl font-black text-white">
            <ClipboardList className="h-7 w-7 text-emerald-300" />
            Implantação guiada para escritórios
          </h2>
          <p className="max-w-4xl text-slate-300">Piloto de 30 dias sem custo para os escritórios do programa Fundadores, com a sua marca e implantação acompanhada.</p>
        </div>
        <Link to="/cadastro-escritorio" className="inline-flex items-center justify-center gap-2 rounded-xl bg-emerald-400 px-6 py-3 text-sm font-black text-slate-950 transition-colors hover:bg-emerald-300">
          Quero o piloto
          <ArrowRight className="h-4 w-4" />
        </Link>
      </section>

      <p className="mt-6 text-xs leading-relaxed text-slate-500">
        O F-Insight não é corretora, não faz custódia, não executa ordens e não emite recomendação de investimento.
        As ferramentas de compliance apoiam os controles internos do escritório e não substituem a análise do diretor responsável nem orientação jurídica.
      </p>
    </Layout>
  );
}
