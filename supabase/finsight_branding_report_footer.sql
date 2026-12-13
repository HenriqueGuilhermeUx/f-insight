-- F-Insight white-label persistente: rodapé de relatório por escritório.
--
-- Contexto: a marca do escritório já mora em public.finsight_tenant_branding
-- (logo_url, cores, disclosure) e em public.finsight_tenants (name,
-- brand_name). Faltava só o rodapé dos relatórios, que a tela white-label
-- edita e que antes vivia apenas no navegador/memória da API.
--
-- Como aplicar: rodar manualmente no SQL Editor do Supabase de produção
-- ANTES ou DEPOIS do deploy da API — a API grava sem esta coluna enquanto
-- ela não existir e passa a persistir o rodapé assim que ela for criada.
-- Idempotente: pode rodar mais de uma vez.

alter table public.finsight_tenant_branding
  add column if not exists report_footer text
    not null default 'Relatório gerado pela plataforma F-Insight White Label.';
