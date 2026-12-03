-- F-Insight: instalação completa do banco do zero (projeto Supabase novo, sem clientes).
-- Gerado a partir dos arquivos abaixo, nesta ordem. Pode rodar mais de uma vez (idempotente).
-- Não inclui schema.sql (tabelas legadas sem uso), content_schedule_migration.sql (já coberto por finsight_education_contents),
-- mvp-demo-policies.sql e market_cache_mvp_write_policies.sql (políticas abertas de demonstração).


-- ============================================================
-- finsight_professional_multitenant.sql
-- ============================================================
-- F-Insight Professional secure multitenant foundation
-- Namespaced for the shared AV Data Hub Supabase project.
-- Safe to rerun: tables/indexes/functions/policies are idempotent or replaced.

create extension if not exists pgcrypto;

create table if not exists public.finsight_tenants (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  brand_name text not null,
  cnpj text,
  owner_name text,
  owner_email text,
  phone text,
  status text not null default 'active' check (status in ('active','inactive')),
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_tenant_memberships (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin','advisor','client')),
  status text not null default 'active' check (status in ('active','inactive')),
  created_at timestamptz not null default now(),
  unique (tenant_id, user_id)
);

create unique index if not exists finsight_membership_one_active_tenant_per_user
  on public.finsight_tenant_memberships(user_id)
  where status = 'active';

create table if not exists public.finsight_tenant_branding (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null unique references public.finsight_tenants(id) on delete cascade,
  logo_url text,
  primary_color text not null default '#22d3ee',
  secondary_color text not null default '#10b981',
  disclosure text not null default 'Conteúdo educacional e informativo. Não representa recomendação individual, extrato, custódia ou posição real do cliente.',
  updated_at timestamptz not null default now()
);

create table if not exists public.finsight_advisor_profiles (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  auth_user_id uuid references auth.users(id) on delete set null,
  name text not null,
  email text not null,
  phone text,
  role_title text not null default 'Assessor de Investimentos',
  status text not null default 'invite_sent' check (status in ('invite_sent','active','inactive')),
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_client_profiles (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  advisor_id uuid references public.finsight_advisor_profiles(id) on delete set null,
  auth_user_id uuid references auth.users(id) on delete set null,
  name text not null,
  email text not null,
  phone text,
  investor_profile text not null default 'moderado' check (investor_profile in ('conservador','moderado','arrojado')),
  education_level text not null default 'intermediario' check (education_level in ('iniciante','intermediario','avancado')),
  interests text[] not null default '{}',
  status text not null default 'invite_sent' check (status in ('invite_sent','active','inactive')),
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_invites (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  target_type text not null check (target_type in ('advisor','client')),
  target_id uuid not null,
  role text not null check (role in ('advisor','client')),
  token text not null unique,
  email text not null,
  expires_at timestamptz not null default (now() + interval '14 days'),
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_reports (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  advisor_id uuid references public.finsight_advisor_profiles(id) on delete set null,
  ticker text,
  title text not null,
  summary text,
  report_type text not null default 'educacional' check (report_type in ('valuation','macro','educacional','reuniao')),
  pdf_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_report_assignments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  report_id uuid not null references public.finsight_reports(id) on delete cascade,
  client_id uuid not null references public.finsight_client_profiles(id) on delete cascade,
  assigned_by uuid references public.finsight_advisor_profiles(id) on delete set null,
  status text not null default 'published',
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_education_contents (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  title text not null,
  category text not null,
  description text,
  body text,
  origin text not null default 'office' check (origin in ('f_insight','office','advisor')),
  status text not null default 'published' check (status in ('draft','scheduled','published')),
  scheduled_at timestamptz,
  published_at timestamptz,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_content_assignments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  content_id uuid not null references public.finsight_education_contents(id) on delete cascade,
  client_id uuid not null references public.finsight_client_profiles(id) on delete cascade,
  assigned_by uuid references public.finsight_advisor_profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.finsight_audit_logs (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.finsight_tenants(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  entity_type text,
  entity_id uuid,
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create index if not exists idx_finsight_memberships_tenant on public.finsight_tenant_memberships(tenant_id);
create index if not exists idx_finsight_memberships_user on public.finsight_tenant_memberships(user_id);
create index if not exists idx_finsight_advisors_tenant on public.finsight_advisor_profiles(tenant_id);
create index if not exists idx_finsight_clients_tenant on public.finsight_client_profiles(tenant_id);
create index if not exists idx_finsight_clients_advisor on public.finsight_client_profiles(advisor_id);
create index if not exists idx_finsight_invites_token on public.finsight_invites(token);
create index if not exists idx_finsight_reports_tenant on public.finsight_reports(tenant_id);
create index if not exists idx_finsight_contents_tenant on public.finsight_education_contents(tenant_id);

create or replace function public.finsight_current_tenant_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select tenant_id
  from public.finsight_tenant_memberships
  where user_id = auth.uid() and status = 'active'
  order by created_at
  limit 1
$$;

create or replace function public.finsight_current_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role
  from public.finsight_tenant_memberships
  where user_id = auth.uid() and status = 'active'
  order by created_at
  limit 1
$$;

create or replace function public.finsight_is_member(p_tenant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.finsight_tenant_memberships
    where user_id = auth.uid() and tenant_id = p_tenant_id and status = 'active'
  )
$$;

create or replace function public.finsight_is_staff(p_tenant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.finsight_tenant_memberships
    where user_id = auth.uid() and tenant_id = p_tenant_id and status = 'active' and role in ('admin','advisor')
  )
$$;

create or replace function public.finsight_is_admin(p_tenant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.finsight_tenant_memberships
    where user_id = auth.uid() and tenant_id = p_tenant_id and status = 'active' and role = 'admin'
  )
$$;

create or replace function public.finsight_my_identity()
returns table (tenant_id uuid, role text)
language sql
stable
security definer
set search_path = public
as $$
  select m.tenant_id, m.role
  from public.finsight_tenant_memberships m
  where m.user_id = auth.uid() and m.status = 'active'
  order by m.created_at
  limit 1
$$;

create or replace function public.finsight_create_tenant(
  p_name text,
  p_brand_name text,
  p_cnpj text default null,
  p_owner_name text default null,
  p_owner_email text default null,
  p_phone text default null,
  p_primary_color text default '#22d3ee',
  p_secondary_color text default '#10b981'
)
returns table (tenant_id uuid, advisor_id uuid)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_tenant_id uuid;
  v_advisor_id uuid;
begin
  if v_user_id is null then
    raise exception 'authentication required';
  end if;

  select email into v_email
  from auth.users
  where id = v_user_id and email_confirmed_at is not null;

  if v_email is null then
    raise exception 'confirmed email required';
  end if;

  if exists (select 1 from public.finsight_tenant_memberships where user_id = v_user_id and status = 'active') then
    raise exception 'user already belongs to an active tenant';
  end if;

  insert into public.finsight_tenants (name, brand_name, cnpj, owner_name, owner_email, phone)
  values (
    nullif(trim(p_name), ''),
    coalesce(nullif(trim(p_brand_name), ''), nullif(trim(p_name), '')),
    nullif(trim(coalesce(p_cnpj, '')), ''),
    coalesce(nullif(trim(coalesce(p_owner_name, '')), ''), split_part(v_email, '@', 1)),
    coalesce(nullif(trim(coalesce(p_owner_email, '')), ''), v_email),
    nullif(trim(coalesce(p_phone, '')), '')
  ) returning id into v_tenant_id;

  insert into public.finsight_tenant_memberships (tenant_id, user_id, role)
  values (v_tenant_id, v_user_id, 'admin');

  insert into public.finsight_tenant_branding (tenant_id, primary_color, secondary_color)
  values (v_tenant_id, coalesce(nullif(p_primary_color,''),'#22d3ee'), coalesce(nullif(p_secondary_color,''),'#10b981'));

  insert into public.finsight_advisor_profiles (tenant_id, auth_user_id, name, email, phone, role_title, status)
  values (
    v_tenant_id,
    v_user_id,
    coalesce(nullif(trim(coalesce(p_owner_name, '')), ''), split_part(v_email, '@', 1)),
    v_email,
    nullif(trim(coalesce(p_phone, '')), ''),
    'Administrador do Escritório',
    'active'
  ) returning id into v_advisor_id;

  insert into public.finsight_audit_logs (tenant_id, actor_user_id, action, entity_type, entity_id)
  values (v_tenant_id, v_user_id, 'tenant.created', 'tenant', v_tenant_id);

  return query select v_tenant_id, v_advisor_id;
end;
$$;

create or replace function public.finsight_create_advisor_invite(
  p_name text,
  p_email text,
  p_phone text default null,
  p_role_title text default 'Assessor de Investimentos'
)
returns table (advisor_id uuid, invite_token text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tenant_id uuid := public.finsight_current_tenant_id();
  v_advisor_id uuid;
  v_token text := encode(gen_random_bytes(18), 'hex');
begin
  if v_tenant_id is null or not public.finsight_is_admin(v_tenant_id) then
    raise exception 'admin membership required';
  end if;

  insert into public.finsight_advisor_profiles (tenant_id, name, email, phone, role_title, status)
  values (v_tenant_id, trim(p_name), lower(trim(p_email)), nullif(trim(coalesce(p_phone,'')),''), coalesce(nullif(trim(p_role_title),''),'Assessor de Investimentos'), 'invite_sent')
  returning id into v_advisor_id;

  insert into public.finsight_invites (tenant_id, target_type, target_id, role, token, email)
  values (v_tenant_id, 'advisor', v_advisor_id, 'advisor', v_token, lower(trim(p_email)));

  return query select v_advisor_id, v_token;
end;
$$;

create or replace function public.finsight_create_client_invite(
  p_name text,
  p_email text,
  p_phone text default null,
  p_investor_profile text default 'moderado',
  p_education_level text default 'intermediario',
  p_interests text[] default '{}',
  p_advisor_id uuid default null
)
returns table (client_id uuid, invite_token text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tenant_id uuid := public.finsight_current_tenant_id();
  v_client_id uuid;
  v_token text := encode(gen_random_bytes(18), 'hex');
begin
  if v_tenant_id is null or not public.finsight_is_staff(v_tenant_id) then
    raise exception 'staff membership required';
  end if;

  if p_advisor_id is not null and not exists (
    select 1 from public.finsight_advisor_profiles where id = p_advisor_id and tenant_id = v_tenant_id
  ) then
    raise exception 'advisor does not belong to tenant';
  end if;

  insert into public.finsight_client_profiles (
    tenant_id, advisor_id, name, email, phone, investor_profile, education_level, interests, status
  ) values (
    v_tenant_id,
    p_advisor_id,
    trim(p_name),
    lower(trim(p_email)),
    nullif(trim(coalesce(p_phone,'')),''),
    p_investor_profile,
    p_education_level,
    coalesce(p_interests, '{}'),
    'invite_sent'
  ) returning id into v_client_id;

  insert into public.finsight_invites (tenant_id, target_type, target_id, role, token, email)
  values (v_tenant_id, 'client', v_client_id, 'client', v_token, lower(trim(p_email)));

  return query select v_client_id, v_token;
end;
$$;

create or replace function public.finsight_get_invite(p_token text)
returns table (
  valid boolean,
  role text,
  target_name text,
  tenant_name text,
  brand_name text,
  expires_at timestamptz,
  accepted_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  select
    (i.accepted_at is null and i.expires_at > now()) as valid,
    i.role,
    case when i.target_type = 'advisor' then a.name else c.name end as target_name,
    t.name,
    t.brand_name,
    i.expires_at,
    i.accepted_at
  from public.finsight_invites i
  join public.finsight_tenants t on t.id = i.tenant_id
  left join public.finsight_advisor_profiles a on i.target_type = 'advisor' and a.id = i.target_id
  left join public.finsight_client_profiles c on i.target_type = 'client' and c.id = i.target_id
  where i.token = p_token
  limit 1;
end;
$$;

create or replace function public.finsight_accept_invite(p_token text)
returns table (tenant_id uuid, role text)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_invite public.finsight_invites%rowtype;
begin
  if v_user_id is null then
    raise exception 'authentication required';
  end if;

  select lower(email) into v_email from auth.users where id = v_user_id;
  select * into v_invite from public.finsight_invites where token = p_token for update;

  if v_invite.id is null or v_invite.accepted_at is not null or v_invite.expires_at <= now() then
    raise exception 'invite invalid or expired';
  end if;
  if v_email is distinct from lower(v_invite.email) then
    raise exception 'invite email mismatch';
  end if;
  if exists (select 1 from public.finsight_tenant_memberships where user_id = v_user_id and status = 'active') then
    raise exception 'user already belongs to an active tenant';
  end if;

  insert into public.finsight_tenant_memberships (tenant_id, user_id, role)
  values (v_invite.tenant_id, v_user_id, v_invite.role);

  if v_invite.target_type = 'advisor' then
    update public.finsight_advisor_profiles set auth_user_id = v_user_id, status = 'active' where id = v_invite.target_id and tenant_id = v_invite.tenant_id;
  else
    update public.finsight_client_profiles set auth_user_id = v_user_id, status = 'active' where id = v_invite.target_id and tenant_id = v_invite.tenant_id;
  end if;

  update public.finsight_invites set accepted_at = now() where id = v_invite.id;

  return query select v_invite.tenant_id, v_invite.role;
end;
$$;

alter table public.finsight_tenants enable row level security;
alter table public.finsight_tenant_memberships enable row level security;
alter table public.finsight_tenant_branding enable row level security;
alter table public.finsight_advisor_profiles enable row level security;
alter table public.finsight_client_profiles enable row level security;
alter table public.finsight_invites enable row level security;
alter table public.finsight_reports enable row level security;
alter table public.finsight_report_assignments enable row level security;
alter table public.finsight_education_contents enable row level security;
alter table public.finsight_content_assignments enable row level security;
alter table public.finsight_audit_logs enable row level security;

drop policy if exists finsight_tenants_select on public.finsight_tenants;
drop policy if exists finsight_tenants_update on public.finsight_tenants;
create policy finsight_tenants_select on public.finsight_tenants for select to authenticated using (public.finsight_is_member(id));
create policy finsight_tenants_update on public.finsight_tenants for update to authenticated using (public.finsight_is_admin(id)) with check (public.finsight_is_admin(id));

drop policy if exists finsight_memberships_select on public.finsight_tenant_memberships;
drop policy if exists finsight_memberships_manage on public.finsight_tenant_memberships;
create policy finsight_memberships_select on public.finsight_tenant_memberships for select to authenticated using (user_id = auth.uid() or public.finsight_is_admin(tenant_id));
create policy finsight_memberships_manage on public.finsight_tenant_memberships for all to authenticated using (public.finsight_is_admin(tenant_id)) with check (public.finsight_is_admin(tenant_id));

drop policy if exists finsight_branding_select on public.finsight_tenant_branding;
drop policy if exists finsight_branding_manage on public.finsight_tenant_branding;
create policy finsight_branding_select on public.finsight_tenant_branding for select to authenticated using (public.finsight_is_member(tenant_id));
create policy finsight_branding_manage on public.finsight_tenant_branding for all to authenticated using (public.finsight_is_admin(tenant_id)) with check (public.finsight_is_admin(tenant_id));

drop policy if exists finsight_advisors_select on public.finsight_advisor_profiles;
drop policy if exists finsight_advisors_manage on public.finsight_advisor_profiles;
create policy finsight_advisors_select on public.finsight_advisor_profiles for select to authenticated using (public.finsight_is_member(tenant_id));
create policy finsight_advisors_manage on public.finsight_advisor_profiles for all to authenticated using (public.finsight_is_admin(tenant_id)) with check (public.finsight_is_admin(tenant_id));

drop policy if exists finsight_clients_select on public.finsight_client_profiles;
drop policy if exists finsight_clients_manage on public.finsight_client_profiles;
create policy finsight_clients_select on public.finsight_client_profiles for select to authenticated using (public.finsight_is_staff(tenant_id) or auth_user_id = auth.uid());
create policy finsight_clients_manage on public.finsight_client_profiles for all to authenticated using (public.finsight_is_staff(tenant_id)) with check (public.finsight_is_staff(tenant_id));

drop policy if exists finsight_invites_staff on public.finsight_invites;
create policy finsight_invites_staff on public.finsight_invites for all to authenticated using (public.finsight_is_staff(tenant_id)) with check (public.finsight_is_staff(tenant_id));

drop policy if exists finsight_reports_select on public.finsight_reports;
drop policy if exists finsight_reports_manage on public.finsight_reports;
create policy finsight_reports_select on public.finsight_reports for select to authenticated using (
  public.finsight_is_staff(tenant_id) or exists (
    select 1 from public.finsight_report_assignments ra
    join public.finsight_client_profiles cp on cp.id = ra.client_id
    where ra.report_id = finsight_reports.id and cp.auth_user_id = auth.uid()
  )
);
create policy finsight_reports_manage on public.finsight_reports for all to authenticated using (public.finsight_is_staff(tenant_id)) with check (public.finsight_is_staff(tenant_id));

drop policy if exists finsight_report_assignments_select on public.finsight_report_assignments;
drop policy if exists finsight_report_assignments_manage on public.finsight_report_assignments;
create policy finsight_report_assignments_select on public.finsight_report_assignments for select to authenticated using (
  public.finsight_is_staff(tenant_id) or exists (
    select 1 from public.finsight_client_profiles cp where cp.id = client_id and cp.auth_user_id = auth.uid()
  )
);
create policy finsight_report_assignments_manage on public.finsight_report_assignments for all to authenticated using (public.finsight_is_staff(tenant_id)) with check (public.finsight_is_staff(tenant_id));

drop policy if exists finsight_contents_select on public.finsight_education_contents;
drop policy if exists finsight_contents_manage on public.finsight_education_contents;
create policy finsight_contents_select on public.finsight_education_contents for select to authenticated using (
  public.finsight_is_staff(tenant_id)
  or (status = 'published' and public.finsight_is_member(tenant_id))
);
create policy finsight_contents_manage on public.finsight_education_contents for all to authenticated using (public.finsight_is_staff(tenant_id)) with check (public.finsight_is_staff(tenant_id));

drop policy if exists finsight_content_assignments_select on public.finsight_content_assignments;
drop policy if exists finsight_content_assignments_manage on public.finsight_content_assignments;
create policy finsight_content_assignments_select on public.finsight_content_assignments for select to authenticated using (
  public.finsight_is_staff(tenant_id) or exists (
    select 1 from public.finsight_client_profiles cp where cp.id = client_id and cp.auth_user_id = auth.uid()
  )
);
create policy finsight_content_assignments_manage on public.finsight_content_assignments for all to authenticated using (public.finsight_is_staff(tenant_id)) with check (public.finsight_is_staff(tenant_id));

drop policy if exists finsight_audit_admin_select on public.finsight_audit_logs;
drop policy if exists finsight_audit_staff_insert on public.finsight_audit_logs;
create policy finsight_audit_admin_select on public.finsight_audit_logs for select to authenticated using (tenant_id is not null and public.finsight_is_admin(tenant_id));
create policy finsight_audit_staff_insert on public.finsight_audit_logs for insert to authenticated with check (tenant_id is not null and public.finsight_is_staff(tenant_id) and actor_user_id = auth.uid());

revoke all on function public.finsight_create_tenant(text,text,text,text,text,text,text,text) from public, anon;
revoke all on function public.finsight_create_advisor_invite(text,text,text,text) from public, anon;
revoke all on function public.finsight_create_client_invite(text,text,text,text,text,text[],uuid) from public, anon;
revoke all on function public.finsight_accept_invite(text) from public, anon;
revoke all on function public.finsight_my_identity() from public, anon;
revoke all on function public.finsight_get_invite(text) from public;

grant execute on function public.finsight_create_tenant(text,text,text,text,text,text,text,text) to authenticated;
grant execute on function public.finsight_create_advisor_invite(text,text,text,text) to authenticated;
grant execute on function public.finsight_create_client_invite(text,text,text,text,text,text[],uuid) to authenticated;
grant execute on function public.finsight_accept_invite(text) to authenticated;
grant execute on function public.finsight_my_identity() to authenticated;
grant execute on function public.finsight_get_invite(text) to anon, authenticated;

-- ============================================================
-- finsight_professional_private_helpers.sql
-- ============================================================
-- F-Insight Professional helper hardening.
-- Applied to production after finsight_professional_multitenant.sql.

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create or replace function private.finsight_current_tenant_id() returns uuid language sql stable security definer set search_path=public as $$
 select tenant_id from public.finsight_tenant_memberships where user_id=auth.uid() and status='active' order by created_at limit 1
$$;
create or replace function private.finsight_is_member(p_tenant_id uuid) returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.finsight_tenant_memberships where user_id=auth.uid() and tenant_id=p_tenant_id and status='active')
$$;
create or replace function private.finsight_is_staff(p_tenant_id uuid) returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.finsight_tenant_memberships where user_id=auth.uid() and tenant_id=p_tenant_id and status='active' and role in ('admin','advisor'))
$$;
create or replace function private.finsight_is_admin(p_tenant_id uuid) returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.finsight_tenant_memberships where user_id=auth.uid() and tenant_id=p_tenant_id and status='active' and role='admin')
$$;
create or replace function private.finsight_can_read_report(p_report_id uuid) returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.finsight_report_assignments ra join public.finsight_client_profiles cp on cp.id=ra.client_id where ra.report_id=p_report_id and cp.auth_user_id=auth.uid())
$$;
create or replace function private.finsight_can_read_content(p_content_id uuid) returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.finsight_content_assignments ca join public.finsight_client_profiles cp on cp.id=ca.client_id where ca.content_id=p_content_id and cp.auth_user_id=auth.uid())
 or (not exists(select 1 from public.finsight_content_assignments ca2 where ca2.content_id=p_content_id) and exists(select 1 from public.finsight_education_contents ec where ec.id=p_content_id and ec.status='published' and private.finsight_is_member(ec.tenant_id)))
$$;

revoke all on function private.finsight_current_tenant_id() from public,anon;
revoke all on function private.finsight_is_member(uuid) from public,anon;
revoke all on function private.finsight_is_staff(uuid) from public,anon;
revoke all on function private.finsight_is_admin(uuid) from public,anon;
revoke all on function private.finsight_can_read_report(uuid) from public,anon;
revoke all on function private.finsight_can_read_content(uuid) from public,anon;
grant execute on function private.finsight_current_tenant_id() to authenticated;
grant execute on function private.finsight_is_member(uuid) to authenticated;
grant execute on function private.finsight_is_staff(uuid) to authenticated;
grant execute on function private.finsight_is_admin(uuid) to authenticated;
grant execute on function private.finsight_can_read_report(uuid) to authenticated;
grant execute on function private.finsight_can_read_content(uuid) to authenticated;

create or replace function public.finsight_my_identity() returns table(tenant_id uuid,role text) language sql stable security invoker set search_path=public as $$
 select m.tenant_id,m.role from public.finsight_tenant_memberships m where m.user_id=auth.uid() and m.status='active' order by m.created_at limit 1
$$;

create or replace function public.finsight_create_advisor_invite(p_name text,p_email text,p_phone text default null,p_role_title text default 'Assessor de Investimentos')
returns table(advisor_id uuid,invite_token text) language plpgsql security invoker set search_path=public,private as $$
declare v_tenant uuid:=private.finsight_current_tenant_id(); v_advisor uuid; v_token text:=encode(gen_random_bytes(18),'hex');
begin
 if v_tenant is null or not private.finsight_is_admin(v_tenant) then raise exception 'admin membership required'; end if;
 insert into public.finsight_advisor_profiles(tenant_id,name,email,phone,role_title,status) values(v_tenant,trim(p_name),lower(trim(p_email)),nullif(trim(coalesce(p_phone,'')),''),coalesce(nullif(trim(p_role_title),''),'Assessor de Investimentos'),'invite_sent') returning id into v_advisor;
 insert into public.finsight_invites(tenant_id,target_type,target_id,role,token,email) values(v_tenant,'advisor',v_advisor,'advisor',v_token,lower(trim(p_email)));
 return query select v_advisor,v_token;
end $$;

create or replace function public.finsight_create_client_invite(p_name text,p_email text,p_phone text default null,p_investor_profile text default 'moderado',p_education_level text default 'intermediario',p_interests text[] default '{}',p_advisor_id uuid default null)
returns table(client_id uuid,invite_token text) language plpgsql security invoker set search_path=public,private as $$
declare v_tenant uuid:=private.finsight_current_tenant_id(); v_client uuid; v_token text:=encode(gen_random_bytes(18),'hex');
begin
 if v_tenant is null or not private.finsight_is_staff(v_tenant) then raise exception 'staff membership required'; end if;
 if p_advisor_id is not null and not exists(select 1 from public.finsight_advisor_profiles where id=p_advisor_id and tenant_id=v_tenant) then raise exception 'advisor does not belong to tenant'; end if;
 insert into public.finsight_client_profiles(tenant_id,advisor_id,name,email,phone,investor_profile,education_level,interests,status)
 values(v_tenant,p_advisor_id,trim(p_name),lower(trim(p_email)),nullif(trim(coalesce(p_phone,'')),''),p_investor_profile,p_education_level,coalesce(p_interests,'{}'),'invite_sent') returning id into v_client;
 insert into public.finsight_invites(tenant_id,target_type,target_id,role,token,email) values(v_tenant,'client',v_client,'client',v_token,lower(trim(p_email)));
 return query select v_client,v_token;
end $$;

drop policy if exists finsight_tenants_select on public.finsight_tenants; create policy finsight_tenants_select on public.finsight_tenants for select to authenticated using(private.finsight_is_member(id));
drop policy if exists finsight_tenants_update on public.finsight_tenants; create policy finsight_tenants_update on public.finsight_tenants for update to authenticated using(private.finsight_is_admin(id)) with check(private.finsight_is_admin(id));
drop policy if exists finsight_memberships_select on public.finsight_tenant_memberships; create policy finsight_memberships_select on public.finsight_tenant_memberships for select to authenticated using(user_id=auth.uid() or private.finsight_is_admin(tenant_id));
drop policy if exists finsight_memberships_manage on public.finsight_tenant_memberships; create policy finsight_memberships_manage on public.finsight_tenant_memberships for all to authenticated using(private.finsight_is_admin(tenant_id)) with check(private.finsight_is_admin(tenant_id));
drop policy if exists finsight_branding_select on public.finsight_tenant_branding; create policy finsight_branding_select on public.finsight_tenant_branding for select to authenticated using(private.finsight_is_member(tenant_id));
drop policy if exists finsight_branding_manage on public.finsight_tenant_branding; create policy finsight_branding_manage on public.finsight_tenant_branding for all to authenticated using(private.finsight_is_admin(tenant_id)) with check(private.finsight_is_admin(tenant_id));
drop policy if exists finsight_advisors_select on public.finsight_advisor_profiles; create policy finsight_advisors_select on public.finsight_advisor_profiles for select to authenticated using(private.finsight_is_member(tenant_id));
drop policy if exists finsight_advisors_manage on public.finsight_advisor_profiles; create policy finsight_advisors_manage on public.finsight_advisor_profiles for all to authenticated using(private.finsight_is_admin(tenant_id)) with check(private.finsight_is_admin(tenant_id));
drop policy if exists finsight_clients_select on public.finsight_client_profiles; create policy finsight_clients_select on public.finsight_client_profiles for select to authenticated using(private.finsight_is_staff(tenant_id) or auth_user_id=auth.uid());
drop policy if exists finsight_clients_manage on public.finsight_client_profiles; create policy finsight_clients_manage on public.finsight_client_profiles for all to authenticated using(private.finsight_is_staff(tenant_id)) with check(private.finsight_is_staff(tenant_id));
drop policy if exists finsight_invites_staff on public.finsight_invites; create policy finsight_invites_staff on public.finsight_invites for all to authenticated using(private.finsight_is_staff(tenant_id)) with check(private.finsight_is_staff(tenant_id));
drop policy if exists finsight_reports_select on public.finsight_reports; create policy finsight_reports_select on public.finsight_reports for select to authenticated using(private.finsight_is_staff(tenant_id) or private.finsight_can_read_report(id));
drop policy if exists finsight_reports_manage on public.finsight_reports; create policy finsight_reports_manage on public.finsight_reports for all to authenticated using(private.finsight_is_staff(tenant_id)) with check(private.finsight_is_staff(tenant_id));
drop policy if exists finsight_report_assignments_select on public.finsight_report_assignments; create policy finsight_report_assignments_select on public.finsight_report_assignments for select to authenticated using(private.finsight_is_staff(tenant_id) or private.finsight_can_read_report(report_id));
drop policy if exists finsight_report_assignments_manage on public.finsight_report_assignments; create policy finsight_report_assignments_manage on public.finsight_report_assignments for all to authenticated using(private.finsight_is_staff(tenant_id)) with check(private.finsight_is_staff(tenant_id));
drop policy if exists finsight_contents_select on public.finsight_education_contents; create policy finsight_contents_select on public.finsight_education_contents for select to authenticated using(private.finsight_is_staff(tenant_id) or private.finsight_can_read_content(id));
drop policy if exists finsight_contents_manage on public.finsight_education_contents; create policy finsight_contents_manage on public.finsight_education_contents for all to authenticated using(private.finsight_is_staff(tenant_id)) with check(private.finsight_is_staff(tenant_id));
drop policy if exists finsight_content_assignments_select on public.finsight_content_assignments; create policy finsight_content_assignments_select on public.finsight_content_assignments for select to authenticated using(private.finsight_is_staff(tenant_id) or private.finsight_can_read_content(content_id));
drop policy if exists finsight_content_assignments_manage on public.finsight_content_assignments; create policy finsight_content_assignments_manage on public.finsight_content_assignments for all to authenticated using(private.finsight_is_staff(tenant_id)) with check(private.finsight_is_staff(tenant_id));
drop policy if exists finsight_audit_select on public.finsight_audit_logs; create policy finsight_audit_select on public.finsight_audit_logs for select to authenticated using(tenant_id is not null and private.finsight_is_admin(tenant_id));
drop policy if exists finsight_audit_staff_insert on public.finsight_audit_logs;
drop policy if exists finsight_audit_admin_select on public.finsight_audit_logs;
drop policy if exists finsight_audit_insert on public.finsight_audit_logs; create policy finsight_audit_insert on public.finsight_audit_logs for insert to authenticated with check(tenant_id is not null and private.finsight_is_staff(tenant_id) and actor_user_id=auth.uid());

do $$ begin revoke all on function public.finsight_current_tenant_id() from public,anon,authenticated; exception when undefined_function then null; end $$;
do $$ begin revoke all on function public.finsight_current_role() from public,anon,authenticated; exception when undefined_function then null; end $$;
do $$ begin revoke all on function public.finsight_is_member(uuid) from public,anon,authenticated; exception when undefined_function then null; end $$;
do $$ begin revoke all on function public.finsight_is_staff(uuid) from public,anon,authenticated; exception when undefined_function then null; end $$;
do $$ begin revoke all on function public.finsight_is_admin(uuid) from public,anon,authenticated; exception when undefined_function then null; end $$;
do $$ begin revoke all on function public.finsight_can_read_report(uuid) from public,anon,authenticated; exception when undefined_function then null; end $$;
do $$ begin revoke all on function public.finsight_can_read_content(uuid) from public,anon,authenticated; exception when undefined_function then null; end $$;
drop function if exists public.finsight_current_tenant_id();
drop function if exists public.finsight_current_role();
drop function if exists public.finsight_is_member(uuid);
drop function if exists public.finsight_is_staff(uuid);
drop function if exists public.finsight_is_admin(uuid);
drop function if exists public.finsight_can_read_report(uuid);
drop function if exists public.finsight_can_read_content(uuid);

-- ============================================================
-- finsight_professional_auth_claims.sql
-- ============================================================
-- F-Insight Professional server-controlled authorization claims.
-- Applied after the multitenant foundation and private helper hardening.

create or replace function public.finsight_create_tenant(p_name text,p_brand_name text,p_cnpj text default null,p_owner_name text default null,p_owner_email text default null,p_phone text default null,p_primary_color text default '#22d3ee',p_secondary_color text default '#10b981')
returns table(tenant_id uuid,advisor_id uuid) language plpgsql security definer set search_path=public,auth as $$
declare v_user uuid:=auth.uid(); v_email text; v_tenant uuid; v_advisor uuid;
begin
 if v_user is null then raise exception 'authentication required'; end if;
 select email into v_email from auth.users where id=v_user and email_confirmed_at is not null;
 if v_email is null then raise exception 'confirmed email required'; end if;
 if exists(select 1 from public.finsight_tenant_memberships where user_id=v_user and status='active') then raise exception 'user already belongs to active tenant'; end if;
 insert into public.finsight_tenants(name,brand_name,cnpj,owner_name,owner_email,phone)
 values(nullif(trim(p_name),''),coalesce(nullif(trim(p_brand_name),''),nullif(trim(p_name),'')),nullif(trim(coalesce(p_cnpj,'')),''),coalesce(nullif(trim(coalesce(p_owner_name,'')),''),split_part(v_email,'@',1)),coalesce(nullif(trim(coalesce(p_owner_email,'')),''),v_email),nullif(trim(coalesce(p_phone,'')),'')) returning id into v_tenant;
 insert into public.finsight_tenant_memberships(tenant_id,user_id,role) values(v_tenant,v_user,'admin');
 insert into public.finsight_tenant_branding(tenant_id,primary_color,secondary_color) values(v_tenant,coalesce(nullif(p_primary_color,''),'#22d3ee'),coalesce(nullif(p_secondary_color,''),'#10b981'));
 insert into public.finsight_advisor_profiles(tenant_id,auth_user_id,name,email,phone,role_title,status)
 values(v_tenant,v_user,coalesce(nullif(trim(coalesce(p_owner_name,'')),''),split_part(v_email,'@',1)),v_email,nullif(trim(coalesce(p_phone,'')),''),'Administrador do Escritório','active') returning id into v_advisor;
 update auth.users set raw_app_meta_data=coalesce(raw_app_meta_data,'{}'::jsonb)||jsonb_build_object('role','admin','tenant_id',v_tenant::text) where id=v_user;
 insert into public.finsight_audit_logs(tenant_id,actor_user_id,action,entity_type,entity_id) values(v_tenant,v_user,'tenant.created','tenant',v_tenant);
 return query select v_tenant,v_advisor;
end $$;

create or replace function public.finsight_accept_invite(p_token text)
returns table(tenant_id uuid,role text) language plpgsql security definer set search_path=public,auth as $$
declare v_user uuid:=auth.uid(); v_email text; v_invite public.finsight_invites%rowtype;
begin
 if v_user is null then raise exception 'authentication required'; end if;
 select lower(email) into v_email from auth.users where id=v_user;
 select * into v_invite from public.finsight_invites where token=p_token for update;
 if v_invite.id is null or v_invite.accepted_at is not null or v_invite.expires_at<=now() then raise exception 'invite invalid or expired'; end if;
 if v_email is distinct from lower(v_invite.email) then raise exception 'invite email mismatch'; end if;
 if exists(select 1 from public.finsight_tenant_memberships where user_id=v_user and status='active') then raise exception 'user already belongs to active tenant'; end if;
 insert into public.finsight_tenant_memberships(tenant_id,user_id,role) values(v_invite.tenant_id,v_user,v_invite.role);
 if v_invite.target_type='advisor' then update public.finsight_advisor_profiles set auth_user_id=v_user,status='active' where id=v_invite.target_id and tenant_id=v_invite.tenant_id;
 else update public.finsight_client_profiles set auth_user_id=v_user,status='active' where id=v_invite.target_id and tenant_id=v_invite.tenant_id; end if;
 update public.finsight_invites set accepted_at=now() where id=v_invite.id;
 update auth.users set raw_app_meta_data=coalesce(raw_app_meta_data,'{}'::jsonb)||jsonb_build_object('role',v_invite.role,'tenant_id',v_invite.tenant_id::text) where id=v_user;
 return query select v_invite.tenant_id,v_invite.role;
end $$;

-- ============================================================
-- finsight_professional_operational_persistence.sql
-- ============================================================
-- F-Insight Professional operational persistence.
-- Applied to production after finsight_professional_private_helpers.sql.
-- Uses private tenant helpers for row-level isolation.

create table if not exists public.advisor_client_messages (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  advisor_id uuid references public.finsight_advisor_profiles(id) on delete set null,
  client_id uuid references public.finsight_client_profiles(id) on delete set null,
  actor_user_id uuid default auth.uid(),
  sender_role text not null check (sender_role in ('admin','advisor','client')),
  subject text not null,
  body text not null,
  topic text not null default 'education' check (topic in ('report','news','macro','education','meeting','question')),
  status text not null default 'sent' check (status in ('sent','read','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists advisor_client_messages_tenant_created_idx on public.advisor_client_messages(tenant_id, created_at desc);
create index if not exists advisor_client_messages_client_created_idx on public.advisor_client_messages(client_id, created_at desc);
alter table public.advisor_client_messages enable row level security;

drop policy if exists advisor_client_messages_select on public.advisor_client_messages;
create policy advisor_client_messages_select on public.advisor_client_messages for select to authenticated using (
  private.finsight_is_staff(tenant_id)
  or exists (
    select 1 from public.finsight_client_profiles cp
    where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
  )
);
drop policy if exists advisor_client_messages_insert on public.advisor_client_messages;
create policy advisor_client_messages_insert on public.advisor_client_messages for insert to authenticated with check (
  actor_user_id = auth.uid()
  and (
    private.finsight_is_staff(tenant_id)
    or (
      sender_role = 'client'
      and exists (
        select 1 from public.finsight_client_profiles cp
        where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
      )
    )
  )
);
drop policy if exists advisor_client_messages_update on public.advisor_client_messages;
create policy advisor_client_messages_update on public.advisor_client_messages for update to authenticated
using (
  private.finsight_is_staff(tenant_id)
  or exists (
    select 1 from public.finsight_client_profiles cp
    where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
  )
)
with check (
  private.finsight_is_staff(tenant_id)
  or exists (
    select 1 from public.finsight_client_profiles cp
    where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
  )
);
drop policy if exists advisor_client_messages_delete on public.advisor_client_messages;
create policy advisor_client_messages_delete on public.advisor_client_messages for delete to authenticated using (private.finsight_is_staff(tenant_id));
grant select, insert, update, delete on public.advisor_client_messages to authenticated;

create table if not exists public.follow_up_tasks (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  advisor_id uuid references public.finsight_advisor_profiles(id) on delete set null,
  client_id uuid references public.finsight_client_profiles(id) on delete set null,
  client_name text not null,
  client_profile text not null default 'moderado',
  title text not null,
  reason text not null check (reason in ('report','macro','content','risk','meeting','news')),
  priority text not null default 'media' check (priority in ('alta','media','baixa')),
  suggested_action text not null default '',
  script text not null default '',
  status text not null default 'open' check (status in ('open','done')),
  due_at timestamptz not null,
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  updated_at timestamptz not null default now()
);
create index if not exists follow_up_tasks_tenant_status_due_idx on public.follow_up_tasks(tenant_id, status, due_at);
create index if not exists follow_up_tasks_advisor_due_idx on public.follow_up_tasks(advisor_id, due_at);
alter table public.follow_up_tasks enable row level security;
drop policy if exists follow_up_tasks_select on public.follow_up_tasks;
create policy follow_up_tasks_select on public.follow_up_tasks for select to authenticated using (private.finsight_is_staff(tenant_id));
drop policy if exists follow_up_tasks_insert on public.follow_up_tasks;
create policy follow_up_tasks_insert on public.follow_up_tasks for insert to authenticated with check (private.finsight_is_staff(tenant_id));
drop policy if exists follow_up_tasks_update on public.follow_up_tasks;
create policy follow_up_tasks_update on public.follow_up_tasks for update to authenticated using (private.finsight_is_staff(tenant_id)) with check (private.finsight_is_staff(tenant_id));
drop policy if exists follow_up_tasks_delete on public.follow_up_tasks;
create policy follow_up_tasks_delete on public.follow_up_tasks for delete to authenticated using (private.finsight_is_staff(tenant_id));
grant select, insert, update, delete on public.follow_up_tasks to authenticated;

create table if not exists public.scheduled_updates (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.finsight_tenants(id) on delete cascade,
  created_by uuid not null default auth.uid(),
  title text not null,
  kind text not null check (kind in ('macro','news','content','report','meeting','risk')),
  audience text not null check (audience in ('all_clients','client_segment','specific_client','advisors')),
  channel text not null check (channel in ('portal','email','whatsapp','crm')),
  frequency text not null check (frequency in ('daily','weekly','monthly','event_driven')),
  day_of_week text,
  run_time text,
  status text not null default 'active' check (status in ('active','paused')),
  last_run_at timestamptz,
  next_run_at timestamptz not null,
  description text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists scheduled_updates_tenant_status_next_idx on public.scheduled_updates(tenant_id, status, next_run_at);
alter table public.scheduled_updates enable row level security;
drop policy if exists scheduled_updates_select on public.scheduled_updates;
create policy scheduled_updates_select on public.scheduled_updates for select to authenticated using (private.finsight_is_staff(tenant_id));
drop policy if exists scheduled_updates_insert on public.scheduled_updates;
create policy scheduled_updates_insert on public.scheduled_updates for insert to authenticated with check (created_by = auth.uid() and private.finsight_is_staff(tenant_id));
drop policy if exists scheduled_updates_update on public.scheduled_updates;
create policy scheduled_updates_update on public.scheduled_updates for update to authenticated using (private.finsight_is_staff(tenant_id)) with check (private.finsight_is_staff(tenant_id));
drop policy if exists scheduled_updates_delete on public.scheduled_updates;
create policy scheduled_updates_delete on public.scheduled_updates for delete to authenticated using (private.finsight_is_staff(tenant_id));
grant select, insert, update, delete on public.scheduled_updates to authenticated;

-- ============================================================
-- finsight_professional_operational_grants_hardening.sql
-- ============================================================
-- Restrict newly created operational tables to authenticated CRUD only.
revoke all on public.advisor_client_messages from anon, authenticated;
revoke all on public.follow_up_tasks from anon, authenticated;
revoke all on public.scheduled_updates from anon, authenticated;

grant select, insert, update, delete on public.advisor_client_messages to authenticated;
grant select, insert, update, delete on public.follow_up_tasks to authenticated;
grant select, insert, update, delete on public.scheduled_updates to authenticated;

-- ============================================================
-- live_data_foundation.sql
-- ============================================================
-- F-Insight production foundation
-- Run this in Supabase SQL Editor.
-- Goal: Supabase as main database + live news/indicators cache + cron logs.

create extension if not exists pgcrypto;

-- 1) Notícias ao vivo/cacheadas pelo backend
create table if not exists public.market_news (
  id uuid primary key default gen_random_uuid(),
  provider text not null default 'finnhub',
  provider_id text not null,
  category text not null default 'general',
  title text not null,
  summary text,
  source text,
  url text,
  image_url text,
  published_at timestamptz not null default now(),
  tags text[] not null default '{}',
  sentiment text not null default 'neutral',
  raw jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(provider, provider_id)
);

create index if not exists idx_market_news_published_at on public.market_news(published_at desc);
create index if not exists idx_market_news_category on public.market_news(category);
create index if not exists idx_market_news_tags on public.market_news using gin(tags);

-- 2) Indicadores/preços cacheados pelo backend
create table if not exists public.market_indicator_snapshots (
  id uuid primary key default gen_random_uuid(),
  symbol text not null,
  provider text not null default 'finnhub',
  last_price numeric,
  change numeric,
  change_percent numeric,
  avg_volume numeric,
  candles jsonb not null default '{}'::jsonb,
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(symbol, provider)
);

create index if not exists idx_market_indicator_snapshots_symbol on public.market_indicator_snapshots(symbol);
create index if not exists idx_market_indicator_snapshots_fetched_at on public.market_indicator_snapshots(fetched_at desc);

-- 3) Snapshots macro do Banco Central / fontes públicas
create table if not exists public.market_macro_snapshots (
  id uuid primary key default gen_random_uuid(),
  source text not null,
  payload jsonb not null default '{}'::jsonb,
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists idx_market_macro_snapshots_fetched_at on public.market_macro_snapshots(fetched_at desc);

-- 4) Logs de execução dos crons/refreshs
create table if not exists public.market_refresh_runs (
  id uuid primary key default gen_random_uuid(),
  kind text not null,
  status text not null,
  metadata jsonb not null default '{}'::jsonb,
  ran_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists idx_market_refresh_runs_kind on public.market_refresh_runs(kind);
create index if not exists idx_market_refresh_runs_ran_at on public.market_refresh_runs(ran_at desc);

-- 5) Rotinas programadas reais no banco
create table if not exists public.scheduled_updates (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade,
  title text not null,
  kind text not null,
  audience text not null default 'all_clients',
  channel text not null default 'portal',
  frequency text not null default 'weekly',
  day_of_week text,
  time text,
  status text not null default 'active',
  last_run_at timestamptz,
  next_run_at timestamptz,
  description text,
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_scheduled_updates_tenant on public.scheduled_updates(tenant_id);
create index if not exists idx_scheduled_updates_status on public.scheduled_updates(status);
create index if not exists idx_scheduled_updates_next_run on public.scheduled_updates(next_run_at);

-- 6) Follow-ups reais do assessor
create table if not exists public.follow_up_tasks (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade,
  advisor_id uuid references public.advisor_profiles(id) on delete set null,
  client_id uuid references public.client_profiles(id) on delete cascade,
  client_name text,
  client_profile text,
  title text not null,
  reason text not null,
  priority text not null default 'media',
  suggested_action text,
  script text,
  status text not null default 'open',
  due_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_follow_up_tasks_tenant on public.follow_up_tasks(tenant_id);
create index if not exists idx_follow_up_tasks_status on public.follow_up_tasks(status);
create index if not exists idx_follow_up_tasks_due_at on public.follow_up_tasks(due_at);

-- 7) Comunicação assessor-cliente restrita a assuntos econômicos/educacionais
create table if not exists public.advisor_client_messages (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.tenants(id) on delete cascade,
  advisor_id uuid references public.advisor_profiles(id) on delete set null,
  client_id uuid references public.client_profiles(id) on delete cascade,
  sender_role text not null,
  subject text,
  body text not null,
  topic text not null default 'educational',
  status text not null default 'sent',
  related_report_id uuid references public.reports(id) on delete set null,
  related_content_id uuid references public.education_contents(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists idx_advisor_client_messages_tenant on public.advisor_client_messages(tenant_id);
create index if not exists idx_advisor_client_messages_client on public.advisor_client_messages(client_id);
create index if not exists idx_advisor_client_messages_created_at on public.advisor_client_messages(created_at desc);

-- 8) Solicitações da Central de Contato
create table if not exists public.contact_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid references public.finsight_tenants(id) on delete cascade,
  advisor_id uuid references public.finsight_advisor_profiles(id) on delete set null,
  client_id uuid references public.finsight_client_profiles(id) on delete set null,
  requester_role text not null,
  requester_name text,
  requester_email text,
  subject text not null,
  message text,
  status text not null default 'open',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_contact_requests_tenant on public.contact_requests(tenant_id);
create index if not exists idx_contact_requests_status on public.contact_requests(status);

-- RLS: manter ativo. Backend usa service_role. Front usa políticas MVP enquanto não tiver auth tenant-aware completo.
alter table public.market_news enable row level security;
alter table public.market_indicator_snapshots enable row level security;
alter table public.market_macro_snapshots enable row level security;
alter table public.market_refresh_runs enable row level security;
alter table public.scheduled_updates enable row level security;
alter table public.follow_up_tasks enable row level security;
alter table public.advisor_client_messages enable row level security;
alter table public.contact_requests enable row level security;

-- Leitura pública/demo para dados de mercado.
drop policy if exists "public read market news" on public.market_news;
create policy "public read market news" on public.market_news for select to anon, authenticated using (true);

drop policy if exists "public read market indicators" on public.market_indicator_snapshots;
create policy "public read market indicators" on public.market_indicator_snapshots for select to anon, authenticated using (true);

drop policy if exists "public read market macro" on public.market_macro_snapshots;
create policy "public read market macro" on public.market_macro_snapshots for select to anon, authenticated using (true);

drop policy if exists "public read refresh runs" on public.market_refresh_runs;
create policy "public read refresh runs" on public.market_refresh_runs for select to anon, authenticated using (true);

-- MVP: allow anon/auth to manage workflow tables until tenant-aware auth is finalized.
drop policy if exists "mvp manage scheduled updates" on public.scheduled_updates;
create policy "mvp manage scheduled updates" on public.scheduled_updates for all to anon, authenticated using (true) with check (true);

drop policy if exists "mvp manage follow ups" on public.follow_up_tasks;
create policy "mvp manage follow ups" on public.follow_up_tasks for all to anon, authenticated using (true) with check (true);

drop policy if exists "mvp manage advisor client messages" on public.advisor_client_messages;
create policy "mvp manage advisor client messages" on public.advisor_client_messages for all to anon, authenticated using (true) with check (true);

drop policy if exists "mvp manage contact requests" on public.contact_requests;
create policy "mvp manage contact requests" on public.contact_requests for all to anon, authenticated using (true) with check (true);

-- ============================================================
-- 20260917_market_persistence.sql
-- ============================================================
-- (begin removido: arquivo consolidado)

create table if not exists public.market_news (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  provider_id text not null,
  category text,
  title text not null,
  summary text,
  source text,
  url text,
  image_url text,
  published_at timestamptz,
  tags jsonb not null default '[]'::jsonb,
  sentiment text,
  raw jsonb,
  created_at timestamptz not null default now(),
  constraint market_news_provider_id_unique unique (provider, provider_id)
);

create index if not exists idx_market_news_published_at
  on public.market_news (published_at desc);

alter table public.market_news enable row level security;

create table if not exists public.market_indicator_snapshots (
  id uuid primary key default gen_random_uuid(),
  symbol text not null,
  provider text not null,
  last_price numeric,
  change numeric,
  change_percent numeric,
  avg_volume numeric,
  candles jsonb,
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint market_indicator_symbol_provider_unique unique (symbol, provider)
);

create index if not exists idx_market_indicator_fetched_at
  on public.market_indicator_snapshots (fetched_at desc);

alter table public.market_indicator_snapshots enable row level security;

create table if not exists public.market_macro_snapshots (
  id uuid primary key default gen_random_uuid(),
  source text not null,
  payload jsonb not null,
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists idx_market_macro_fetched_at
  on public.market_macro_snapshots (fetched_at desc);

alter table public.market_macro_snapshots enable row level security;

create table if not exists public.market_refresh_runs (
  id uuid primary key default gen_random_uuid(),
  kind text not null,
  status text not null,
  metadata jsonb not null default '{}'::jsonb,
  ran_at timestamptz not null default now()
);

create index if not exists idx_market_refresh_runs_ran_at
  on public.market_refresh_runs (ran_at desc);

alter table public.market_refresh_runs enable row level security;

comment on table public.market_news is
  'F-Insight market/news cache; backend service-role access only.';

comment on table public.market_indicator_snapshots is
  'F-Insight market indicator cache; backend service-role access only.';

comment on table public.market_macro_snapshots is
  'F-Insight macro cache; backend service-role access only.';

comment on table public.market_refresh_runs is
  'F-Insight refresh telemetry; backend service-role access only.';

-- (commit removido)

-- ============================================================
-- 20260917_watchlist_alerts.sql
-- ============================================================
-- (begin removido: arquivo consolidado)

create table if not exists public.finsight_watchlist_items (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  ticker text not null,
  name text not null,
  type text not null default 'stock',
  created_at timestamptz not null default now(),
  constraint finsight_watchlist_user_ticker_unique unique (user_id, ticker)
);

create index if not exists idx_finsight_watchlist_user_created
  on public.finsight_watchlist_items (user_id, created_at);

alter table public.finsight_watchlist_items enable row level security;

create table if not exists public.finsight_price_alerts (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  ticker text not null,
  type text not null,
  value numeric not null,
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  triggered_at timestamptz null
);

create index if not exists idx_finsight_alerts_user_created
  on public.finsight_price_alerts (user_id, created_at desc);

create index if not exists idx_finsight_alerts_active_ticker
  on public.finsight_price_alerts (ticker, enabled)
  where enabled = true;

alter table public.finsight_price_alerts enable row level security;

-- Intentionally no anon/authenticated policies here.
-- The F-Insight backend uses the Supabase service-role credential and remains
-- the only supported access path for these tables until user JWT ownership
-- is wired end-to-end.

comment on table public.finsight_watchlist_items is
  'Persistent F-Insight user watchlist; backend service-role access only.';

comment on table public.finsight_price_alerts is
  'Persistent F-Insight user price/market alerts; backend service-role access only.';

-- (commit removido)

-- ============================================================
-- 20260918_billing_invoices.sql
-- ============================================================
-- (begin removido: arquivo consolidado)

create table if not exists public.billing_invoices (
  id uuid primary key default gen_random_uuid(),
  tenant_id text,
  plan_id text not null,
  plan_name text not null,
  customer_name text,
  customer_email text,
  customer_tax_id text,
  amount_cents integer not null check (amount_cents >= 0),
  currency text not null default 'BRL',
  status text not null default 'pending',
  provider text not null default 'woovi',
  correlation_id text not null unique,
  provider_charge_id text,
  payment_link_url text,
  br_code text,
  qr_code_image text,
  metadata jsonb not null default '{}'::jsonb,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_billing_invoices_tenant_created
  on public.billing_invoices (tenant_id, created_at desc);

create index if not exists idx_billing_invoices_status_created
  on public.billing_invoices (status, created_at desc);

alter table public.billing_invoices enable row level security;

comment on table public.billing_invoices is
  'F-Insight billing invoices. Backend secret-key access only; no public RLS policies.';

-- (commit removido)

-- ============================================================
-- billing_woovi_mvp.sql
-- ============================================================
-- F-Insight Billing MVP - Woovi/Pix
-- Rode este SQL no Supabase antes de usar cobrança real.

create extension if not exists pgcrypto;

create table if not exists public.billing_invoices (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid null,
  plan_id text not null,
  plan_name text not null,
  customer_name text not null,
  customer_email text null,
  customer_tax_id text null,
  amount_cents integer not null,
  currency text not null default 'BRL',
  status text not null default 'pending',
  provider text not null default 'woovi',
  correlation_id text not null unique,
  provider_charge_id text null,
  payment_link_url text null,
  br_code text null,
  qr_code_image text null,
  paid_at timestamptz null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_billing_invoices_tenant_id on public.billing_invoices(tenant_id);
create index if not exists idx_billing_invoices_status on public.billing_invoices(status);
create index if not exists idx_billing_invoices_correlation_id on public.billing_invoices(correlation_id);

alter table public.billing_invoices enable row level security;

-- MVP: leitura pública apenas para demo/admin frontend.
-- Em produção, trocar por políticas com auth/tenant.
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'billing_invoices'
      and policyname = 'billing invoices public read mvp'
  ) then
    create policy "billing invoices public read mvp"
      on public.billing_invoices
      for select
      using (true);
  end if;
end $$;

-- ============================================================
-- public_portal_mvp.sql
-- ============================================================
-- F-Insight Public Portal MVP
-- Captura usuários públicos do /portal para funil, conteúdo e upsell B2B.

create extension if not exists pgcrypto;

create table if not exists public.public_portal_leads (
  id uuid primary key default gen_random_uuid(),
  email text not null unique,
  name text null,
  profile text not null default 'investidor',
  interests text[] not null default array[]::text[],
  source text not null default 'public_portal',
  status text not null default 'active',
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_public_portal_leads_profile on public.public_portal_leads(profile);
create index if not exists idx_public_portal_leads_created_at on public.public_portal_leads(created_at desc);

alter table public.public_portal_leads enable row level security;

-- MVP: permitir cadastro público por e-mail.
-- Em produção, manter insert/update controlado por função/backend se necessário.
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'public_portal_leads'
      and policyname = 'public portal lead insert mvp'
  ) then
    create policy "public portal lead insert mvp"
      on public.public_portal_leads
      for insert
      to anon, authenticated
      with check (true);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'public_portal_leads'
      and policyname = 'public portal lead update own email mvp'
  ) then
    create policy "public portal lead update own email mvp"
      on public.public_portal_leads
      for update
      to anon, authenticated
      using (true)
      with check (true);
  end if;
end $$;

-- ============================================================
-- finsight_privacy_requests.sql
-- ============================================================
-- F-Insight privacy request queue.
-- Gives authenticated users a self-service way to request account/data deletion.

create table if not exists public.finsight_privacy_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  request_email text not null,
  request_type text not null check (request_type in ('account_delete','data_delete')),
  details text,
  status text not null default 'requested' check (status in ('requested','in_review','completed','rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  processed_at timestamptz
);

alter table public.finsight_privacy_requests enable row level security;

revoke all on table public.finsight_privacy_requests from public, anon;
revoke all on table public.finsight_privacy_requests from authenticated;
grant select, insert on table public.finsight_privacy_requests to authenticated;

drop policy if exists finsight_privacy_requests_select_own on public.finsight_privacy_requests;
create policy finsight_privacy_requests_select_own
  on public.finsight_privacy_requests
  for select
  to authenticated
  using (user_id = auth.uid());

drop policy if exists finsight_privacy_requests_insert_own on public.finsight_privacy_requests;
create policy finsight_privacy_requests_insert_own
  on public.finsight_privacy_requests
  for insert
  to authenticated
  with check (user_id = auth.uid());

create index if not exists finsight_privacy_requests_user_created_idx
  on public.finsight_privacy_requests(user_id, created_at desc);
create index if not exists finsight_privacy_requests_status_created_idx
  on public.finsight_privacy_requests(status, created_at asc);

-- ============================================================
-- n8n_automation_foundation.sql
-- ============================================================
-- F-Insight + n8n automation foundation
-- Rode este SQL no Supabase para registrar execuções e eventos das automações.

create extension if not exists pgcrypto;

create table if not exists public.automation_runs (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid null,
  source text not null default 'n8n',
  event_type text not null,
  status text not null default 'received',
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_automation_runs_tenant_id on public.automation_runs(tenant_id);
create index if not exists idx_automation_runs_event_type on public.automation_runs(event_type);
create index if not exists idx_automation_runs_status on public.automation_runs(status);
create index if not exists idx_automation_runs_created_at on public.automation_runs(created_at desc);

alter table public.automation_runs enable row level security;

-- MVP: leitura pública para o painel admin/demo.
-- Em produção, trocar por política com auth/tenant.
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'automation_runs'
      and policyname = 'automation runs public read mvp'
  ) then
    create policy "automation runs public read mvp"
      on public.automation_runs
      for select
      using (true);
  end if;
end $$;

-- ============================================================
-- finsight_compliance_channel.sql
-- ============================================================
-- F-Insight — Canal assessor-cliente com histórico auditável (Central de Compliance).
--
-- Contexto: com a Resolução CVM 178 (fim da exclusividade e figura do diretor responsável),
-- escritórios precisam de controles internos sobre a comunicação com clientes.
-- Esta migration transforma advisor_client_messages em um registro somente de inclusão:
--   * conteúdo imutável depois de enviado (assunto, texto, autor, data);
--   * encadeamento SHA-256 por escritório (qualquer alteração direta no banco quebra a cadeia);
--   * leitura e ciência do cliente registradas uma única vez;
--   * exclusão bloqueada para usuários do app;
--   * eventos de compliance (envio, leitura, ciência, exportação, verificação) em tabela própria.
-- Também registra corretoras/instituições do cliente (atuação multi-corretora) e o diretor responsável.
--
-- Pré-requisitos: finsight_professional_multitenant.sql, finsight_professional_private_helpers.sql
-- e finsight_professional_operational_persistence.sql. Idempotente.

create extension if not exists pgcrypto;

-- 0) Fecha políticas antigas do MVP ------------------------------------------
-- live_data_foundation.sql criava "mvp manage advisor client messages" (FOR ALL, using true),
-- o que deixaria qualquer usuário logado ler, alterar e apagar mensagens de qualquer escritório.
drop policy if exists "mvp manage advisor client messages" on public.advisor_client_messages;
revoke all on public.advisor_client_messages from anon;

-- Garante as colunas da versão profissional (caso a tabela tenha vindo do schema antigo).
alter table public.advisor_client_messages
  add column if not exists actor_user_id uuid default auth.uid(),
  add column if not exists updated_at timestamptz not null default now();

-- Políticas por escritório (mesmas de finsight_professional_operational_persistence.sql).
drop policy if exists advisor_client_messages_select on public.advisor_client_messages;
create policy advisor_client_messages_select on public.advisor_client_messages for select to authenticated using (
  private.finsight_is_staff(tenant_id)
  or exists (
    select 1 from public.finsight_client_profiles cp
    where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
  )
);
drop policy if exists advisor_client_messages_insert on public.advisor_client_messages;
create policy advisor_client_messages_insert on public.advisor_client_messages for insert to authenticated with check (
  private.finsight_is_staff(tenant_id)
  or (
    sender_role = 'client'
    and exists (
      select 1 from public.finsight_client_profiles cp
      where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
    )
  )
);
drop policy if exists advisor_client_messages_update on public.advisor_client_messages;
create policy advisor_client_messages_update on public.advisor_client_messages for update to authenticated
using (
  private.finsight_is_staff(tenant_id)
  or exists (
    select 1 from public.finsight_client_profiles cp
    where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
  )
)
with check (
  private.finsight_is_staff(tenant_id)
  or exists (
    select 1 from public.finsight_client_profiles cp
    where cp.id = client_id and cp.tenant_id = advisor_client_messages.tenant_id and cp.auth_user_id = auth.uid()
  )
);
alter table public.advisor_client_messages enable row level security;
grant select, insert, update on public.advisor_client_messages to authenticated;

-- 1) Novas colunas -----------------------------------------------------------
alter table public.advisor_client_messages
  add column if not exists chain_seq bigint,
  add column if not exists prev_hash text,
  add column if not exists content_hash text,
  add column if not exists institution text,
  add column if not exists compliance_flags text[] not null default '{}',
  add column if not exists reviewed_confirmation boolean not null default false,
  add column if not exists read_at timestamptz,
  add column if not exists acknowledged_at timestamptz,
  add column if not exists acknowledged_by uuid;

create unique index if not exists advisor_client_messages_chain_idx
  on public.advisor_client_messages(tenant_id, chain_seq)
  where chain_seq is not null;

alter table public.finsight_client_profiles
  add column if not exists institutions text[] not null default '{}';

alter table public.finsight_tenants
  add column if not exists responsible_director_name text,
  add column if not exists responsible_director_email text;

-- 2) Eventos de compliance (somente inclusão) ----------------------------------
create table if not exists public.finsight_compliance_events (
  id bigserial primary key,
  -- Sem chave estrangeira de propósito: a trilha de auditoria não pode impedir nem sumir com o registro.
  tenant_id uuid not null,
  actor_user_id uuid default auth.uid(),
  event_type text not null check (event_type in (
    'message_sent', 'message_read', 'message_acknowledged', 'history_exported', 'chain_verified'
  )),
  message_id uuid,
  client_id uuid,
  details jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index if not exists finsight_compliance_events_tenant_idx
  on public.finsight_compliance_events(tenant_id, created_at desc);

alter table public.finsight_compliance_events enable row level security;
revoke all on public.finsight_compliance_events from anon, authenticated;
grant select on public.finsight_compliance_events to authenticated;
grant all on public.finsight_compliance_events to service_role;
grant usage, select on sequence public.finsight_compliance_events_id_seq to service_role;

drop policy if exists finsight_compliance_events_admin_select on public.finsight_compliance_events;
create policy finsight_compliance_events_admin_select on public.finsight_compliance_events
  for select to authenticated using (private.finsight_is_admin(tenant_id));

-- 3) Hash determinístico de uma mensagem --------------------------------------
create or replace function private.finsight_message_hash(
  p_prev_hash text,
  p_chain_seq bigint,
  p_tenant_id uuid,
  p_client_id uuid,
  p_advisor_id uuid,
  p_actor_user_id uuid,
  p_sender_role text,
  p_topic text,
  p_subject text,
  p_body text,
  p_institution text,
  p_flags text[],
  p_created_at timestamptz
) returns text
language sql immutable
set search_path = public, extensions
as $$
  select encode(digest(concat_ws('|',
    coalesce(p_prev_hash, 'GENESIS'),
    p_chain_seq::text,
    p_tenant_id::text,
    coalesce(p_client_id::text, ''),
    coalesce(p_advisor_id::text, ''),
    coalesce(p_actor_user_id::text, ''),
    p_sender_role,
    p_topic,
    p_subject,
    p_body,
    coalesce(p_institution, ''),
    coalesce(array_to_string(p_flags, ','), ''),
    to_char(p_created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
  ), 'sha256'), 'hex')
$$;

-- 4) Inclusão: carimbo de data, autor e encadeamento ---------------------------
create or replace function private.finsight_messages_before_insert()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_last record;
begin
  -- Serializa a cadeia por escritório.
  perform pg_advisory_xact_lock(hashtext('finsight_msg_chain:' || new.tenant_id::text));

  new.created_at := now();
  new.updated_at := new.created_at;
  if auth.uid() is not null then
    new.actor_user_id := auth.uid();
    -- O papel do remetente tem que corresponder a quem está enviando (a equipe não fala "como cliente").
    if new.sender_role = 'client' then
      if not exists (
        select 1 from public.finsight_client_profiles cp
        where cp.id = new.client_id and cp.tenant_id = new.tenant_id and cp.auth_user_id = auth.uid()
      ) then
        raise exception 'Somente o próprio cliente envia mensagens como cliente.' using errcode = '42501';
      end if;
    elsif not private.finsight_is_staff(new.tenant_id) then
      raise exception 'Somente a equipe do escritório envia mensagens como escritório.' using errcode = '42501';
    end if;
  end if;
  new.status := 'sent';
  new.read_at := null;
  new.acknowledged_at := null;
  new.acknowledged_by := null;
  new.compliance_flags := coalesce(new.compliance_flags, '{}');

  select chain_seq, content_hash into v_last
  from public.advisor_client_messages
  where tenant_id = new.tenant_id and chain_seq is not null
  order by chain_seq desc
  limit 1;

  new.chain_seq := coalesce(v_last.chain_seq, 0) + 1;
  new.prev_hash := v_last.content_hash;
  new.content_hash := private.finsight_message_hash(
    new.prev_hash, new.chain_seq, new.tenant_id, new.client_id, new.advisor_id, new.actor_user_id,
    new.sender_role, new.topic, new.subject, new.body, new.institution, new.compliance_flags, new.created_at
  );
  return new;
end;
$$;

drop trigger if exists finsight_messages_before_insert on public.advisor_client_messages;
create trigger finsight_messages_before_insert
  before insert on public.advisor_client_messages
  for each row execute function private.finsight_messages_before_insert();

-- 5) Alteração: só status, leitura e ciência ----------------------------------
create or replace function private.finsight_messages_before_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (new.tenant_id, new.client_id, new.advisor_id, new.actor_user_id, new.sender_role, new.topic,
      new.subject, new.body, new.created_at, new.chain_seq, new.prev_hash, new.content_hash,
      new.institution, new.compliance_flags, new.reviewed_confirmation)
     is distinct from
     (old.tenant_id, old.client_id, old.advisor_id, old.actor_user_id, old.sender_role, old.topic,
      old.subject, old.body, old.created_at, old.chain_seq, old.prev_hash, old.content_hash,
      old.institution, old.compliance_flags, old.reviewed_confirmation) then
    raise exception 'Mensagens registradas não podem ser alteradas (histórico auditável).'
      using errcode = '42501';
  end if;

  -- Leitura e ciência só podem ser registradas por quem recebeu a mensagem:
  -- o cliente (mensagens da equipe) ou a equipe do escritório (mensagens do cliente).
  if (old.read_at is null and new.read_at is not null)
     or (old.acknowledged_at is null and new.acknowledged_at is not null) then
    -- auth.uid() identifica um usuário do app (a função roda como dono, então current_user não serve aqui).
    if auth.uid() is not null and not (
      (old.sender_role <> 'client' and exists (
        select 1 from public.finsight_client_profiles cp
        where cp.id = old.client_id and cp.tenant_id = old.tenant_id and cp.auth_user_id = auth.uid()))
      or (old.sender_role = 'client' and private.finsight_is_staff(old.tenant_id))
    ) then
      raise exception 'Somente o destinatário pode registrar leitura ou ciência.' using errcode = '42501';
    end if;
  end if;

  -- Leitura e ciência são registradas uma única vez e nunca desfeitas.
  if old.read_at is not null then
    new.read_at := old.read_at;
  elsif new.read_at is not null then
    new.read_at := now();
  end if;

  if old.acknowledged_at is not null then
    new.acknowledged_at := old.acknowledged_at;
    new.acknowledged_by := old.acknowledged_by;
  elsif new.acknowledged_at is not null then
    new.acknowledged_at := now();
    new.acknowledged_by := auth.uid();
    new.read_at := coalesce(new.read_at, now());
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists finsight_messages_before_update on public.advisor_client_messages;
create trigger finsight_messages_before_update
  before update on public.advisor_client_messages
  for each row execute function private.finsight_messages_before_update();

-- 6) Exclusão bloqueada para o app ---------------------------------------------
create or replace function private.finsight_messages_before_delete()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('authenticated', 'anon') then
    raise exception 'Mensagens registradas não podem ser excluídas (histórico auditável).'
      using errcode = '42501';
  end if;
  return old;
end;
$$;

drop trigger if exists finsight_messages_before_delete on public.advisor_client_messages;
create trigger finsight_messages_before_delete
  before delete on public.advisor_client_messages
  for each row execute function private.finsight_messages_before_delete();

drop policy if exists advisor_client_messages_delete on public.advisor_client_messages;
revoke delete on public.advisor_client_messages from authenticated, anon;

-- 7) Eventos automáticos de envio, leitura e ciência ---------------------------
create or replace function private.finsight_messages_after_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.finsight_compliance_events (tenant_id, actor_user_id, event_type, message_id, client_id, details)
    values (new.tenant_id, new.actor_user_id, 'message_sent', new.id, new.client_id,
            jsonb_build_object('chain_seq', new.chain_seq, 'flags', new.compliance_flags, 'sender_role', new.sender_role));
  else
    if old.read_at is null and new.read_at is not null then
      insert into public.finsight_compliance_events (tenant_id, event_type, message_id, client_id)
      values (new.tenant_id, 'message_read', new.id, new.client_id);
    end if;
    if old.acknowledged_at is null and new.acknowledged_at is not null then
      insert into public.finsight_compliance_events (tenant_id, event_type, message_id, client_id)
      values (new.tenant_id, 'message_acknowledged', new.id, new.client_id);
    end if;
  end if;
  return null;
end;
$$;

drop trigger if exists finsight_messages_after_change on public.advisor_client_messages;
create trigger finsight_messages_after_change
  after insert or update on public.advisor_client_messages
  for each row execute function private.finsight_messages_after_change();

-- 8) Verificação da cadeia (diretor responsável) --------------------------------
create or replace function public.finsight_compliance_verify_chain(p_tenant_id uuid)
returns table (total bigint, broken bigint, first_broken_id uuid, last_hash text, verified_at timestamptz)
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_prev text := null;
  v_expected text;
  v_total bigint := 0;
  v_broken bigint := 0;
  v_first uuid := null;
begin
  if not private.finsight_is_admin(p_tenant_id) then
    raise exception 'Apenas o admin/diretor responsável do escritório pode verificar o histórico.'
      using errcode = '42501';
  end if;

  for r in
    select * from public.advisor_client_messages
    where tenant_id = p_tenant_id and chain_seq is not null
    order by chain_seq
  loop
    v_total := v_total + 1;
    v_expected := private.finsight_message_hash(
      v_prev, r.chain_seq, r.tenant_id, r.client_id, r.advisor_id, r.actor_user_id,
      r.sender_role, r.topic, r.subject, r.body, r.institution, r.compliance_flags, r.created_at
    );
    if r.content_hash is distinct from v_expected or r.prev_hash is distinct from v_prev or r.chain_seq <> v_total then
      v_broken := v_broken + 1;
      if v_first is null then v_first := r.id; end if;
    end if;
    v_prev := r.content_hash;
  end loop;

  insert into public.finsight_compliance_events (tenant_id, event_type, details)
  values (p_tenant_id, 'chain_verified', jsonb_build_object('total', v_total, 'broken', v_broken));

  return query select v_total, v_broken, v_first, v_prev, now();
end;
$$;

-- 9) Registro de exportação do histórico ---------------------------------------
create or replace function public.finsight_compliance_log_export(p_tenant_id uuid, p_client_id uuid, p_message_count int, p_period text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not private.finsight_is_staff(p_tenant_id) then
    raise exception 'Exportação permitida apenas para a equipe do escritório.' using errcode = '42501';
  end if;
  insert into public.finsight_compliance_events (tenant_id, event_type, client_id, details)
  values (p_tenant_id, 'history_exported', p_client_id,
          jsonb_build_object('messages', p_message_count, 'period', left(coalesce(p_period, ''), 60)));
end;
$$;

revoke all on function public.finsight_compliance_verify_chain(uuid) from public, anon;
revoke all on function public.finsight_compliance_log_export(uuid, uuid, int, text) from public, anon;
grant execute on function public.finsight_compliance_verify_chain(uuid) to authenticated;
grant execute on function public.finsight_compliance_log_export(uuid, uuid, int, text) to authenticated;
revoke all on function private.finsight_message_hash(text, bigint, uuid, uuid, uuid, uuid, text, text, text, text, text, text[], timestamptz) from public, anon;

-- 10) Encadeia mensagens antigas (uma vez), na ordem em que foram criadas -------
do $$
declare
  t uuid;
  r record;
  v_prev text;
  v_seq bigint;
begin
  alter table public.advisor_client_messages disable trigger finsight_messages_before_update;
  for t in select distinct tenant_id from public.advisor_client_messages where chain_seq is null loop
    select chain_seq, content_hash into v_seq, v_prev
      from public.advisor_client_messages
      where tenant_id = t and chain_seq is not null
      order by chain_seq desc limit 1;
    v_seq := coalesce(v_seq, 0);
    for r in
      select * from public.advisor_client_messages
      where tenant_id = t and chain_seq is null
      order by created_at, id
    loop
      v_seq := v_seq + 1;
      update public.advisor_client_messages
         set chain_seq = v_seq,
             prev_hash = v_prev,
             content_hash = private.finsight_message_hash(
               v_prev, v_seq, r.tenant_id, r.client_id, r.advisor_id, r.actor_user_id,
               r.sender_role, r.topic, r.subject, r.body, r.institution, r.compliance_flags, r.created_at)
       where id = r.id
       returning content_hash into v_prev;
    end loop;
  end loop;
  alter table public.advisor_client_messages enable trigger finsight_messages_before_update;
end $$;

-- ============================================================
-- finsight_remove_mvp_policies.sql
-- ============================================================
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
