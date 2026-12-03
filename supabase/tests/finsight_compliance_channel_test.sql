-- Teste do canal auditável (rodar em Postgres local com stubs de auth; ver comentários da migration).
\set ON_ERROR_STOP 0
insert into auth.users(id,email) values ('11111111-1111-1111-1111-111111111111','admin@x'),('22222222-2222-2222-2222-222222222222','assessor@x'),('33333333-3333-3333-3333-333333333333','cliente@x'),('44444444-4444-4444-4444-444444444444','intruso@x');
insert into public.finsight_tenants(id,name,brand_name) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Esc','Esc');
insert into public.finsight_tenant_memberships(tenant_id,user_id,role) values
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','11111111-1111-1111-1111-111111111111','admin'),
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','22222222-2222-2222-2222-222222222222','advisor'),
 ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','33333333-3333-3333-3333-333333333333','client');
insert into public.finsight_client_profiles(id,tenant_id,auth_user_id,name,email,institutions) values ('cccccccc-cccc-cccc-cccc-cccccccccccc','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','33333333-3333-3333-3333-333333333333','Cliente','cliente@x','{XP,BTG}');

set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
\echo '--- 1/2 envio pelo assessor (2 mensagens, data retroativa ignorada)'
insert into public.advisor_client_messages(tenant_id,client_id,sender_role,subject,body,topic,created_at,institution,compliance_flags,reviewed_confirmation)
 values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','cccccccc-cccc-cccc-cccc-cccccccccccc','advisor','Cenário','Texto 1','macro','2020-01-01','XP','{}',false);
insert into public.advisor_client_messages(tenant_id,client_id,sender_role,subject,body,topic,institution,compliance_flags,reviewed_confirmation)
 values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','cccccccc-cccc-cccc-cccc-cccccccccccc','advisor','Relatório','Texto 2 vender','report','BTG','{vender}',true);
select chain_seq, left(prev_hash,8) prev, left(content_hash,8) hash, created_at > now() - interval '1 minute' as data_atual, actor_user_id from public.advisor_client_messages order by chain_seq;
\echo '--- 3 assessor tenta alterar texto (deve falhar)'
update public.advisor_client_messages set body='editado' where chain_seq=1;
\echo '--- 4 assessor tenta excluir (deve falhar)'
delete from public.advisor_client_messages where chain_seq=1;
\echo '--- 5 assessor tenta dar ciência no lugar do cliente (deve falhar)'
update public.advisor_client_messages set acknowledged_at=now() where chain_seq=1;
\echo '--- 6 cliente dá ciência'
select set_config('request.jwt.claim.sub','33333333-3333-3333-3333-333333333333',false);
update public.advisor_client_messages set acknowledged_at=now() where chain_seq=1;
\echo '--- 7 cliente tenta desfazer leitura/ciência (mantém)'
update public.advisor_client_messages set acknowledged_at=null, read_at=null where chain_seq=1;
select chain_seq, read_at is not null lido, acknowledged_at is not null ciente, acknowledged_by from public.advisor_client_messages where chain_seq=1;
\echo '--- 8 intruso não vê nada'
select set_config('request.jwt.claim.sub','44444444-4444-4444-4444-444444444444',false);
select count(*) as intruso_ve from public.advisor_client_messages;
select * from public.finsight_compliance_verify_chain('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
\echo '--- 9 admin verifica cadeia e vê eventos'
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select total, broken from public.finsight_compliance_verify_chain('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select public.finsight_compliance_log_export('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', null, 2, '90 dias');
select event_type, count(*) from public.finsight_compliance_events group by 1 order by 1;
\echo '--- 10 adulteração direta no banco é detectada'
reset role;
alter table public.advisor_client_messages disable trigger finsight_messages_before_update;
update public.advisor_client_messages set body='adulterado' where chain_seq=1;
alter table public.advisor_client_messages enable trigger finsight_messages_before_update;
set role authenticated;
select total, broken, first_broken_id is not null tem_id from public.finsight_compliance_verify_chain('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
\echo '--- 11 assessor não pode verificar (só admin)'
select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
select * from public.finsight_compliance_verify_chain('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
reset role;
\echo '--- 12 assessor tenta enviar como cliente (deve falhar)'
set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
insert into public.advisor_client_messages(tenant_id,client_id,sender_role,subject,body,topic) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','cccccccc-cccc-cccc-cccc-cccccccccccc','client','x','y','question');
\echo '--- 13 cliente envia dúvida e assessor registra leitura'
select set_config('request.jwt.claim.sub','33333333-3333-3333-3333-333333333333',false);
insert into public.advisor_client_messages(tenant_id,client_id,sender_role,subject,body,topic) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','cccccccc-cccc-cccc-cccc-cccccccccccc','client','Dúvida','pergunta','question');
select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
update public.advisor_client_messages set read_at=now() where subject='Dúvida';
select subject, read_at is not null lida from public.advisor_client_messages where subject='Dúvida';
reset role;
