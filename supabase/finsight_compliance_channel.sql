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
