-- Run against an isolated Supabase test database after migrations.
-- Synthetic identities; all changes roll back.
begin;
insert into auth.users(id) values
 ('11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222');
insert into public.user_notes(user_id,id,title,remind_at,is_completed) values
 ('11111111-1111-4111-8111-111111111111','due','due',now()-interval '1 minute',false),
 ('11111111-1111-4111-8111-111111111111','future','future',now()+interval '1 day',false),
 ('11111111-1111-4111-8111-111111111111','completed','completed',now()-interval '1 minute',true),
 ('11111111-1111-4111-8111-111111111111','old','historical',now()-interval '1 minute',false),
 ('22222222-2222-4222-8222-222222222222','due','other user due',now()-interval '1 minute',false);
insert into public.reminder_automation_requests(user_id,note_id) values
 ('11111111-1111-4111-8111-111111111111','due'),
 ('11111111-1111-4111-8111-111111111111','future'),
 ('11111111-1111-4111-8111-111111111111','completed'),
 ('22222222-2222-4222-8222-222222222222','due');
do $$
begin
  if public.process_due_vayu_reminders() <> 2 then raise exception 'Expected only two due active registered reminders'; end if;
  if public.process_due_vayu_reminders() <> 0 then raise exception 'Duplicate runs'; end if;
  if (select count(*) from public.reminder_automation_runs) <> 2 then raise exception 'Unexpected run count'; end if;
end $$;
-- User A cannot see user B's run, forge a run, or invoke the privileged worker.
set local role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-4111-8111-111111111111',true);
do $$
begin
  if (select count(*) from public.reminder_automation_runs) <> 1 then raise exception 'RLS allowed another user run'; end if;
  begin
    perform public.process_due_vayu_reminders();
    raise exception 'Worker executable by client';
  exception when insufficient_privilege then null; end;
  begin
    insert into public.reminder_automation_runs(user_id,note_id,scheduled_at) values
      ('11111111-1111-4111-8111-111111111111','due',now());
    raise exception 'Client wrote run';
  exception when insufficient_privilege then null; end;
  begin
    insert into public.reminder_automation_requests(user_id,note_id) values
      ('22222222-2222-4222-8222-222222222222','due');
    raise exception 'Client registered another user';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
delete from public.user_notes where user_id='11111111-1111-4111-8111-111111111111' and id='due';
do $$ begin
 if exists(select 1 from public.reminder_automation_runs where user_id='11111111-1111-4111-8111-111111111111') then
  raise exception 'Deleted note retained a run';
 end if;
end $$;
rollback;
