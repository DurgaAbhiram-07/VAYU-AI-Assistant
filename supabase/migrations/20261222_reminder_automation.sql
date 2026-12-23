-- Additive one-shot reminder automation. Historical notes are not enrolled.
create table if not exists public.reminder_automation_requests (
  user_id uuid not null,
  note_id text not null,
  created_at timestamptz not null default now(),
  primary key (user_id, note_id),
  foreign key (user_id, note_id) references public.user_notes(user_id, id) on delete cascade
);
alter table public.reminder_automation_requests enable row level security;
revoke all on public.reminder_automation_requests from public, anon, authenticated;
grant select, insert on public.reminder_automation_requests to authenticated;
create policy reminder_requests_owner_select on public.reminder_automation_requests
  for select to authenticated using (auth.uid() = user_id);
create policy reminder_requests_owner_insert on public.reminder_automation_requests
  for insert to authenticated with check (auth.uid() = user_id);

create table if not exists public.reminder_automation_runs (
  user_id uuid not null,
  note_id text not null,
  scheduled_at timestamptz not null,
  triggered_at timestamptz not null default now(),
  primary key (user_id, note_id, scheduled_at),
  foreign key (user_id, note_id) references public.reminder_automation_requests(user_id, note_id) on delete cascade
);
alter table public.reminder_automation_runs enable row level security;
revoke all on public.reminder_automation_runs from public, anon, authenticated;
grant select on public.reminder_automation_runs to authenticated;
create policy reminder_runs_owner_select on public.reminder_automation_runs
  for select to authenticated using (auth.uid() = user_id);

create index if not exists user_notes_pending_reminder_idx
  on public.user_notes(remind_at) where not is_completed and remind_at is not null;

-- One durable run per scheduled time; concurrent workers cannot duplicate a run.
-- No arbitrary URLs, actions, or user data sent to third parties.
create or replace function public.process_due_vayu_reminders()
returns integer language plpgsql security definer set search_path = pg_catalog as $$
declare processed integer;
begin
  with due as (
    select n.user_id, n.id as note_id, n.remind_at
    from public.user_notes n
    join public.reminder_automation_requests q
      on q.user_id = n.user_id and q.note_id = n.id
    where not n.is_completed and n.remind_at <= now()
      and not exists (
        select 1 from public.reminder_automation_runs r
         where r.user_id = n.user_id and r.note_id = n.id
           and r.scheduled_at = n.remind_at
      )
    order by n.remind_at
    limit 100
    for update of n skip locked
  )
  insert into public.reminder_automation_runs(user_id, note_id, scheduled_at)
    select user_id, note_id, remind_at from due
    on conflict do nothing;
  get diagnostics processed = row_count;
  return processed;
end;
$$;
revoke all on function public.process_due_vayu_reminders() from public, anon, authenticated;

-- Supabase Cron runs even when Flutter is closed. Install and schedule
-- separately via the documented setup; the schema can be tested without pg_cron.
