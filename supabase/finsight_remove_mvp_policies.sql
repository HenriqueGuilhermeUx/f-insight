-- F-Insight — remove as políticas abertas da fase de MVP.
--
-- Os scripts schema.sql, mvp-demo-policies.sql, market_cache_mvp_write_policies.sql e live_data_foundation.sql
-- criaram políticas "using (true)" que deixam a chave pública (anon) e qualquer usuário logado
-- ler, gravar e apagar dados de todos os escritórios, e alterar o cache de mercado exibido no site.
-- A API grava o cache de mercado com a service role, então essas políticas não são necessárias.
--
-- Rode a consulta de diagnóstico no fim do arquivo antes e depois. Idempotente; ignora tabelas inexistentes.

do $$
declare
  item record;
begin
  for item in
    select * from (values
      ('mvp anon manage tenants', 'tenants'),
      ('mvp anon manage branding', 'tenant_branding'),
      ('mvp anon manage advisors', 'advisor_profiles'),
      ('mvp anon manage clients', 'client_profiles'),
      ('mvp anon manage invites', 'client_invites'),
      ('mvp anon manage reports', 'reports'),
      ('mvp anon manage report assignments', 'report_assignments'),
      ('mvp anon manage contents', 'education_contents'),
      ('mvp anon manage content assignments', 'content_assignments'),
      ('mvp anon manage logs', 'audit_logs'),
      ('mvp write market news', 'market_news'),
      ('mvp write market indicators', 'market_indicator_snapshots'),
      ('mvp write market macro', 'market_macro_snapshots'),
      ('mvp write refresh runs', 'market_refresh_runs'),
      ('mvp manage scheduled updates', 'scheduled_updates'),
      ('mvp manage follow ups', 'follow_up_tasks'),
      ('mvp manage advisor client messages', 'advisor_client_messages'),
      ('mvp manage contact requests', 'contact_requests'),
      -- Faturas e execuções de automação eram legíveis por qualquer visitante; a API lê com service_role.
      ('billing invoices public read mvp', 'billing_invoices'),
      ('automation runs public read mvp', 'automation_runs'),
      -- Qualquer visitante podia sobrescrever o lead de outro e-mail; o site agora só insere (ON CONFLICT DO NOTHING).
      ('public portal lead update own email mvp', 'public_portal_leads'),
      -- Tabelas legadas de schema.sql (o app usa as tabelas finsight_*): qualquer conta logada gerenciava tudo.
      ('authenticated manage tenants', 'tenants'),
      ('authenticated manage branding', 'tenant_branding'),
      ('authenticated manage advisors', 'advisor_profiles'),
      ('authenticated manage clients', 'client_profiles'),
      ('authenticated manage invites', 'client_invites'),
      ('authenticated manage reports', 'reports'),
      ('authenticated manage report assignments', 'report_assignments'),
      ('authenticated manage contents', 'education_contents'),
      ('authenticated manage content assignments', 'content_assignments'),
      ('authenticated manage logs', 'audit_logs'),
      ('authenticated manage profiles', 'profiles')
    ) as t(policy_name, table_name)
  loop
    if to_regclass('public.' || item.table_name) is not null then
      execute format('drop policy if exists %I on public.%I', item.policy_name, item.table_name);
      raise notice 'removida (se existia): % em %', item.policy_name, item.table_name;
    end if;
  end loop;

  -- Formulário público de contato: continua aceitando envio, mas ninguém lê pela chave pública.
  if to_regclass('public.contact_requests') is not null then
    execute 'drop policy if exists "public insert contact requests" on public.contact_requests';
    execute 'create policy "public insert contact requests" on public.contact_requests for insert to anon, authenticated with check (true)';
    execute 'revoke select, update, delete on public.contact_requests from anon';
  end if;
end $$;

-- Diagnóstico: políticas que ainda liberam tudo para anon/authenticated.
select tablename as tabela, policyname as politica, cmd as operacao, roles
from pg_policies
where schemaname = 'public'
  and (qual = 'true' or with_check = 'true')
  and cmd <> 'SELECT'
order by 1, 2;
