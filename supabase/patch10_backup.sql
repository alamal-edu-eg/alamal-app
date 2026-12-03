-- patch10: nightly in-database backups via pg_cron (zero cost, zero secrets, zero new accounts).
-- Snapshots every data table into backup_runs as JSONB, keeps the last 14 runs.
-- backup_runs has RLS on and NO read policies: anonymous/auth roles cannot read it;
-- restore happens manually through the dashboard SQL editor if ever needed.
create extension if not exists pg_cron;

create table if not exists backup_runs(
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  payload jsonb not null
);
alter table backup_runs enable row level security;  -- no policies = nobody via API can read/write

create or replace function run_backup() returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into backup_runs(payload)
  select jsonb_build_object(
    'schools',         (select coalesce(jsonb_agg(t), '[]') from schools t),
    'profiles',        (select coalesce(jsonb_agg(t), '[]') from profiles t),
    'classes',         (select coalesce(jsonb_agg(t), '[]') from classes t),
    'students',        (select coalesce(jsonb_agg(t), '[]') from students t),
    'parent_students', (select coalesce(jsonb_agg(t), '[]') from parent_students t),
    'subjects',        (select coalesce(jsonb_agg(t), '[]') from subjects t),
    'questions',       (select coalesce(jsonb_agg(t), '[]') from questions t),
    'attempts',        (select coalesce(jsonb_agg(t), '[]') from attempts t),
    'attendance',      (select coalesce(jsonb_agg(t), '[]') from attendance t),
    'fee_plans',       (select coalesce(jsonb_agg(t), '[]') from fee_plans t),
    'fee_payments',    (select coalesce(jsonb_agg(t), '[]') from fee_payments t),
    'audit_log',       (select coalesce(jsonb_agg(t), '[]') from audit_log t),
    'zones',           (select coalesce(jsonb_agg(t), '[]') from zones t),
    'sessions',        (select coalesce(jsonb_agg(t), '[]') from sessions t)
  );
  delete from backup_runs where id not in (select id from backup_runs order by id desc limit 14);
end $$;

-- 01:11 UTC every night
select cron.schedule('alamal-nightly-backup', '11 1 * * *', $job$select run_backup()$job$);
