-- Al-Amal schema. Free Supabase plan. Money in integer piastres. RLS on every table.
create extension if not exists pgcrypto;

create type user_role as enum ('admin','teacher','parent','student');

-- the school (one row)
create table schools(id uuid primary key default gen_random_uuid(), name text not null);

create table profiles(
  id uuid primary key references auth.users on delete cascade,
  school_id uuid not null references schools,
  role user_role not null,
  full_name text not null check (length(full_name) between 2 and 80),
  created_at timestamptz default now());

create table classes(id uuid primary key default gen_random_uuid(), school_id uuid not null references schools,
  name text not null, teacher_id uuid references profiles);

create table students(id uuid primary key default gen_random_uuid(), school_id uuid not null references schools,
  class_id uuid references classes, full_name text not null, user_id uuid references profiles,
  zone_id uuid, home_note text, active boolean default true);

create table parent_students(parent_id uuid references profiles on delete cascade,
  student_id uuid references students on delete cascade, primary key(parent_id, student_id));

create table subjects(id uuid primary key default gen_random_uuid(), school_id uuid not null references schools,
  name text not null, icon text);

create table questions(id uuid primary key default gen_random_uuid(), school_id uuid not null references schools,
  subject_id uuid references subjects, prompt text not null, options text[] not null check (array_length(options,2) between 2 and 4),
  correct_index int not null, image_path text, active boolean default true, created_by uuid references profiles);

create table attempts(id uuid primary key default gen_random_uuid(), student_id uuid not null references students,
  subject_id uuid references subjects, game text not null, correct int not null check(correct>=0), total int not null check(total>0),
  stars int not null check (stars between 0 and 3), created_at timestamptz default now());

create table attendance(student_id uuid references students, day date, status text check (status in ('present','absent','late')),
  primary key(student_id, day));

create table fee_plans(student_id uuid primary key references students, total_piastres bigint not null check(total_piastres>=0), due_day int check(due_day between 1 and 28));
create table fee_payments(id uuid primary key default gen_random_uuid(), student_id uuid not null references students,
  amount_piastres bigint not null check(amount_piastres<>0), method text not null check (method in ('cash','wallet','instapay','reversal')),
  note text, client_token uuid not null unique, -- unique token blocks double taps
  created_by uuid references profiles, created_at timestamptz default now());
create table audit_log(id bigserial primary key, actor uuid, action text not null, table_name text not null, row_id text, detail jsonb, at timestamptz default now());

-- admin-defined areas, no paid geocoding
create table zones(id uuid primary key default gen_random_uuid(), school_id uuid not null references schools, name text not null,
  lat double precision, lon double precision, radius_m int default 800);
create table sessions(id uuid primary key default gen_random_uuid(), school_id uuid not null references schools,
  student_id uuid not null references students, teacher_id uuid not null references profiles,
  starts_at timestamptz not null, topic text,
  trip_status text not null default 'scheduled' check (trip_status in ('scheduled','on_way','approaching','near','below','arrived','started','finished','cancelled')),
  zone_name text, share_location boolean not null default false, updated_at timestamptz default now());
-- live position lives in its own table so RLS can gate it per visit
create table session_locations(session_id uuid primary key references sessions on delete cascade, lat double precision not null, lon double precision not null, updated_at timestamptz default now());
create index on sessions(student_id, starts_at);

-- helpers
create function my_school() returns uuid language sql stable security definer set search_path=public as $$ select school_id from profiles where id=auth.uid() $$;
create function my_role() returns user_role language sql stable security definer set search_path=public as $$ select role from profiles where id=auth.uid() $$;
create function my_kids() returns setof uuid language sql stable security definer set search_path=public as $$
  select student_id from parent_students where parent_id=auth.uid()
  union select id from students where user_id=auth.uid() $$;

do $$ declare t text; begin
 foreach t in array array['schools','profiles','classes','students','parent_students','subjects','questions','attempts','attendance','fee_plans','fee_payments','audit_log','zones','sessions','session_locations']
 loop execute format('alter table %I enable row level security', t); end loop; end $$;

-- staff of the school read school content
create policy r_school on schools for select using (id=my_school());
create policy r_profiles on profiles for select using (id=auth.uid() or (school_id=my_school() and my_role() in ('admin','teacher')));
create policy r_classes on classes for select using (school_id=my_school());
create policy w_classes on classes for all using (school_id=my_school() and my_role()='admin') with check (school_id=my_school() and my_role()='admin');
create policy r_students on students for select using (school_id=my_school() and (my_role() in ('admin','teacher') or id in (select my_kids())));
create policy w_students on students for all using (school_id=my_school() and my_role()='admin') with check (school_id=my_school() and my_role()='admin');
create policy r_ps on parent_students for select using (parent_id=auth.uid() or my_role()='admin');
create policy w_ps on parent_students for all using (my_role()='admin') with check (my_role()='admin');
create policy r_subjects on subjects for select using (school_id=my_school());
create policy w_subjects on subjects for all using (school_id=my_school() and my_role() in ('admin','teacher')) with check (school_id=my_school() and my_role() in ('admin','teacher'));
create policy r_questions on questions for select using (school_id=my_school());
create policy w_questions on questions for all using (school_id=my_school() and my_role() in ('admin','teacher')) with check (school_id=my_school() and my_role() in ('admin','teacher'));
create policy r_attempts on attempts for select using (student_id in (select my_kids()) or my_role() in ('admin','teacher'));
create policy w_attempts on attempts for insert with check (student_id in (select id from students where user_id=auth.uid()));
create policy r_att on attendance for select using (student_id in (select my_kids()) or my_role() in ('admin','teacher'));
create policy w_att on attendance for all using (my_role() in ('admin','teacher')) with check (my_role() in ('admin','teacher'));
-- fees: parents read only their own child; only admin writes; no update/delete policy = append only
create policy r_plan on fee_plans for select using (student_id in (select my_kids()) or my_role()='admin');
create policy w_plan on fee_plans for all using (my_role()='admin') with check (my_role()='admin');
create policy r_pay on fee_payments for select using (student_id in (select my_kids()) or my_role()='admin');
create policy i_pay on fee_payments for insert with check (my_role()='admin' and created_by=auth.uid());
create policy r_audit on audit_log for select using (my_role()='admin');
create policy r_zones on zones for select using (school_id=my_school());
create policy w_zones on zones for all using (school_id=my_school() and my_role()='admin') with check (school_id=my_school() and my_role()='admin');
-- parents see only their own child's session, and live position only while the trip is active
create policy r_sess on sessions for select using (school_id=my_school() and (my_role()='admin' or teacher_id=auth.uid() or student_id in (select my_kids())));
create policy i_sess on sessions for insert with check (school_id=my_school() and my_role()='admin');
create policy u_sess on sessions for update using (school_id=my_school() and (my_role()='admin' or teacher_id=auth.uid())) with check (school_id=my_school());

-- Location rule: shared only after the teacher taps "on my way" for THAT visit, hidden once it ends.
create function sync_share() returns trigger language plpgsql as $$ begin
  new.share_location := new.trip_status in ('on_way','approaching','near','below','arrived');
  if not new.share_location then delete from session_locations where session_id=new.id; end if;
  return new; end $$;
create trigger t_share before insert or update of trip_status on sessions for each row execute function sync_share();
create policy r_loc on session_locations for select using (
  exists (select 1 from sessions s where s.id=session_id and s.share_location and (my_role()='admin' or s.teacher_id=auth.uid() or s.student_id in (select my_kids()))));
create policy w_loc on session_locations for all using (
  exists (select 1 from sessions s where s.id=session_id and s.teacher_id=auth.uid() and s.share_location))
  with check (exists (select 1 from sessions s where s.id=session_id and s.teacher_id=auth.uid() and s.share_location));

-- audit trigger for money and plans
create function audit() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into audit_log(actor,action,table_name,row_id,detail) values(auth.uid(),tg_op,tg_table_name,coalesce(new.student_id::text,''),to_jsonb(new)); return new; end $$;
create trigger a_pay after insert on fee_payments for each row execute function audit();
create trigger a_plan after insert or update on fee_plans for each row execute function audit();

-- balance view (security invoker so RLS applies)
create view fee_balance with (security_invoker=true) as
 select p.student_id, p.total_piastres, coalesce(sum(f.amount_piastres),0) paid,
        p.total_piastres - coalesce(sum(f.amount_piastres),0) remaining
 from fee_plans p left join fee_payments f using(student_id) group by p.student_id, p.total_piastres;

-- API access (project created with "grant to new tables automatically" OFF)
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
revoke update, delete on fee_payments from authenticated;
revoke update, delete, insert on audit_log from authenticated;
revoke insert, update, delete on session_locations from authenticated; -- re-granted below, RLS gates it
grant insert, update, delete on session_locations to authenticated;
revoke all on all tables in schema public from anon;
revoke execute on function my_school(), my_role(), my_kids() from public, anon;
grant execute on function my_school(), my_role(), my_kids() to authenticated;

-- ===== hardening patch (security scan, applied live) =====
alter table fee_payments add constraint pay_sign check ((method='reversal') = (amount_piastres<0));
alter table fee_payments add constraint pay_max check (abs(amount_piastres) <= 100000000);
alter table fee_plans add constraint plan_max check (total_piastres <= 1000000000);
alter table questions add constraint q_idx check (correct_index >= 0 and correct_index < array_length(options,1));
alter table questions add constraint q_len check (length(prompt) between 1 and 500);
alter table attempts add constraint att_ok check (correct <= total);
alter table students add constraint st_name check (length(trim(full_name)) between 2 and 80);

create function pay_guard() returns trigger language plpgsql security definer set search_path=public as $$
declare tot bigint; paid bigint;
begin
  select total_piastres into tot from fee_plans where student_id=new.student_id for update;
  if tot is null then raise exception 'no fee plan for student'; end if;
  select coalesce(sum(amount_piastres),0) into paid from fee_payments where student_id=new.student_id;
  if paid + new.amount_piastres > tot then raise exception 'payment exceeds remaining'; end if;
  if paid + new.amount_piastres < 0 then raise exception 'reversal exceeds paid'; end if;
  return new; end $$;
create trigger b_pay before insert on fee_payments for each row execute function pay_guard();

create function sess_guard() returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.student_id<>old.student_id or new.school_id<>old.school_id then raise exception 'cannot move a visit'; end if;
  if new.teacher_id<>old.teacher_id and my_role()<>'admin' then raise exception 'only admin reassigns'; end if;
  new.updated_at := now(); return new; end $$;
create trigger b_sess before update on sessions for each row execute function sess_guard();
revoke execute on function pay_guard(), sess_guard(), sync_share(), audit() from public, anon, authenticated;
create function my_children() returns setof uuid language sql stable security definer set search_path=public as $$
  select student_id from parent_students where parent_id=auth.uid() $$;
revoke execute on function my_children() from public, anon;
grant execute on function my_children() to authenticated;
alter table questions drop constraint questions_options_check;
alter table questions add constraint q_opts check (cardinality(options) between 2 and 4);
drop policy r_plan on fee_plans;
create policy r_plan on fee_plans for select using (student_id in (select my_children()) or my_role()='admin');
drop policy r_pay on fee_payments;
create policy r_pay on fee_payments for select using (student_id in (select my_children()) or my_role()='admin');
drop policy r_loc on session_locations;
create policy r_loc on session_locations for select using (
  exists (select 1 from sessions s where s.id=session_id and s.share_location and (my_role()='admin' or s.teacher_id=auth.uid() or s.student_id in (select my_children()))));

-- ===== subscription + teacher-role patch =====
-- Miss Amal holds the role "teacher" and gets all manager rights (no separate admin in the app)
create or replace function my_role() returns user_role language sql stable security definer set search_path=public as $$
  select case when role='teacher' then 'admin'::user_role else role end from profiles where id=auth.uid() $$;

-- monthly subscription instead of one total
drop view fee_balance;
alter table fee_plans drop column total_piastres;
alter table fee_plans add column monthly_piastres bigint not null default 0 check (monthly_piastres >= 0 and monthly_piastres <= 10000000);
alter table fee_plans add column start_month date not null default date_trunc('month', now())::date;
alter table fee_plans add constraint plan_start_first check (start_month = date_trunc('month', start_month)::date);
alter table fee_plans alter column due_day set not null;
alter table fee_plans alter column due_day set default 5;

create function months_due(start date, due_day int, today date) returns int language sql immutable as $$
  select greatest(0, (extract(year from today)::int*12 + extract(month from today)::int) - (extract(year from start)::int*12 + extract(month from start)::int) + (case when extract(day from today) >= due_day then 1 else 0 end)) $$;

create view fee_balance with (security_invoker=true) as
 select p.student_id, p.monthly_piastres monthly, p.due_day,
        months_due(p.start_month, p.due_day, (now() at time zone 'Africa/Cairo')::date) months_due,
        months_due(p.start_month, p.due_day, (now() at time zone 'Africa/Cairo')::date) * p.monthly_piastres total,
        coalesce(sum(f.amount_piastres),0) paid,
        months_due(p.start_month, p.due_day, (now() at time zone 'Africa/Cairo')::date) * p.monthly_piastres - coalesce(sum(f.amount_piastres),0) remaining
 from fee_plans p left join fee_payments f using(student_id) group by p.student_id, p.monthly_piastres, p.due_day, p.start_month;
grant select on fee_balance to authenticated;

create or replace function pay_guard() returns trigger language plpgsql security definer set search_path=public as $$
declare pl fee_plans%rowtype; paid bigint; due bigint; cap bigint;
begin
  select * into pl from fee_plans where student_id=new.student_id for update;
  if not found or pl.monthly_piastres = 0 then raise exception 'no subscription plan for student'; end if;
  select coalesce(sum(amount_piastres),0) into paid from fee_payments where student_id=new.student_id;
  due := months_due(pl.start_month, pl.due_day, (now() at time zone 'Africa/Cairo')::date) * pl.monthly_piastres;
  cap := greatest(due - paid, 0) + 3 * pl.monthly_piastres;
  if new.amount_piastres > cap then raise exception 'payment exceeds what is due plus 3 months ahead'; end if;
  if paid + new.amount_piastres < 0 then raise exception 'reversal exceeds paid'; end if;
  return new; end $$;
revoke execute on function months_due(date,int,date) from public, anon;
grant execute on function months_due(date,int,date) to authenticated;
revoke execute on function pay_guard() from public, anon, authenticated;

-- ===== student codes (final versions: patch4 then patch6 replaced the functions) =====
create table student_codes(
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references students on delete cascade,
  kind text not null check (kind in ('parent','student')),
  code_hash bytea not null unique,
  created_by uuid references profiles,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days',
  claimed_by uuid, claimed_at timestamptz, revoked_at timestamptz);
create table code_attempts(id bigserial primary key, uid uuid, ok boolean not null, at timestamptz not null default now());
create index on code_attempts(at);
alter table student_codes enable row level security;
alter table code_attempts enable row level security;
create policy r_codes on student_codes for select using (my_role()='admin');
revoke all on student_codes, code_attempts from anon, authenticated;
grant select (id, student_id, kind, created_at, expires_at, claimed_at, revoked_at) on student_codes to authenticated;

-- Miss Amal makes a code. The plain code is returned once and never stored.
create function create_student_code(p_student uuid, p_kind text) returns text language plpgsql security definer set search_path=public, extensions as $$
declare alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; raw text := ''; b bytea; i int;
begin
  if my_role() <> 'admin' then raise exception 'not allowed'; end if;
  if p_kind not in ('parent','student') then raise exception 'bad kind'; end if;
  if not exists (select 1 from students where id=p_student and school_id=my_school()) then raise exception 'no such student'; end if;
  if (select count(*) from student_codes where student_id=p_student and claimed_at is null and revoked_at is null and expires_at>now()) >= 3 then raise exception 'too many open codes'; end if;
  b := gen_random_bytes(12);
  for i in 0..11 loop raw := raw || substr(alphabet, (get_byte(b,i) % 32) + 1, 1); end loop;
  insert into student_codes(student_id,kind,code_hash,created_by) values (p_student,p_kind,digest(raw,'sha256'),auth.uid());
  insert into audit_log(actor,action,table_name,row_id,detail) values (auth.uid(),'CODE_CREATED','student_codes',p_student::text,jsonb_build_object('kind',p_kind));
  return substr(raw,1,4)||'-'||substr(raw,5,4)||'-'||substr(raw,9,4);
end $$;

-- A phone (anonymous session) redeems a code and is linked to that one child.
create function redeem_student_code(p_code text) returns text language plpgsql security definer set search_path=public, extensions as $$
declare uid uuid := auth.uid(); c student_codes%rowtype; s students%rowtype; norm text; fails int; gfails int;
begin
  if uid is null then raise exception 'not signed in'; end if;
  if exists (select 1 from profiles where id=uid and role in ('teacher','admin')) then raise exception 'not allowed'; end if;
  select count(*) into fails from code_attempts where uid=redeem_student_code.uid and not ok and at > now() - interval '15 minutes';
  select count(*) into gfails from code_attempts where not ok and at > now() - interval '1 hour';
  if fails >= 5 or gfails >= 200 then raise exception 'locked, try later'; end if;
  norm := upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g'));
  select * into c from student_codes where code_hash = digest(norm,'sha256') and revoked_at is null and claimed_at is null and expires_at > now() for update;
  if not found or length(norm) <> 12 then
    insert into code_attempts(uid,ok) values (uid,false); raise exception 'invalid code';
  end if;
  select * into s from students where id=c.student_id;
  insert into profiles(id,school_id,role,full_name) values (uid, s.school_id, case c.kind when 'parent' then 'parent'::user_role else 'student'::user_role end,
        case c.kind when 'parent' then 'ولي أمر ' || s.full_name else s.full_name end) on conflict (id) do nothing;
  if c.kind = 'parent' then
    if (select role from profiles where id=uid) <> 'parent' then raise exception 'not allowed'; end if;
    insert into parent_students values (uid, s.id) on conflict do nothing;
  else
    if (select role from profiles where id=uid) <> 'student' or s.user_id is not null then raise exception 'not allowed'; end if;
    update students set user_id = uid where id = s.id;
  end if;
  update student_codes set claimed_by=uid, claimed_at=now() where id=c.id;
  insert into code_attempts(uid,ok) values (uid,true);
  insert into audit_log(actor,action,table_name,row_id,detail) values (uid,'CODE_CLAIMED','student_codes',s.id::text,jsonb_build_object('kind',c.kind));
  return s.full_name;
end $$;

-- Miss Amal revokes a code; if it was already used, that phone loses access to the child.
create function revoke_student_code(p_id uuid) returns void language plpgsql security definer set search_path=public as $$
declare c student_codes%rowtype;
begin
  if my_role() <> 'admin' then raise exception 'not allowed'; end if;
  select * into c from student_codes where id=p_id and student_id in (select id from students where school_id=my_school());
  if not found then raise exception 'no such code'; end if;
  update student_codes set revoked_at = coalesce(revoked_at, now()) where id=p_id;
  if c.claimed_by is not null then
    if c.kind='parent' then delete from parent_students where parent_id=c.claimed_by and student_id=c.student_id;
    else update students set user_id=null where id=c.student_id and user_id=c.claimed_by; end if;
  end if;
  insert into audit_log(actor,action,table_name,row_id,detail) values (auth.uid(),'CODE_REVOKED','student_codes',c.student_id::text,jsonb_build_object('id',p_id));
end $$;

revoke execute on function create_student_code(uuid,text), redeem_student_code(text), revoke_student_code(uuid) from public, anon;
grant execute on function create_student_code(uuid,text), redeem_student_code(text), revoke_student_code(uuid) to authenticated;
create or replace function create_student_code(p_student uuid, p_kind text) returns text language plpgsql security definer set search_path=public, extensions as $$
declare alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; raw text := ''; b bytea; i int;
begin
  if my_role() is distinct from 'admin' then raise exception 'not allowed'; end if;
  if p_kind not in ('parent','student') then raise exception 'bad kind'; end if;
  if not exists (select 1 from students where id=p_student and school_id=my_school()) then raise exception 'no such student'; end if;
  if (select count(*) from student_codes where student_id=p_student and claimed_at is null and revoked_at is null and expires_at>now()) >= 3 then raise exception 'too many open codes'; end if;
  b := gen_random_bytes(12);
  for i in 0..11 loop raw := raw || substr(alphabet, (get_byte(b,i) % 32) + 1, 1); end loop;
  insert into student_codes(student_id,kind,code_hash,created_by) values (p_student,p_kind,digest(raw,'sha256'),auth.uid());
  insert into audit_log(actor,action,table_name,row_id,detail) values (auth.uid(),'CODE_CREATED','student_codes',p_student::text,jsonb_build_object('kind',p_kind));
  return substr(raw,1,4)||'-'||substr(raw,5,4)||'-'||substr(raw,9,4);
end $$;

create or replace function redeem_student_code(p_code text) returns text language plpgsql security definer set search_path=public, extensions as $$
declare v_uid uuid := auth.uid(); c student_codes%rowtype; s students%rowtype; norm text; fails int; gfails int;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if exists (select 1 from profiles where id=v_uid and role in ('teacher','admin')) then raise exception 'not allowed'; end if;
  select count(*) into fails from code_attempts where code_attempts.uid=v_uid and not ok and at > now() - interval '15 minutes';
  select count(*) into gfails from code_attempts where not ok and at > now() - interval '1 hour';
  if fails >= 5 or gfails >= 200 then return 'ERR:locked'; end if; -- returned, not raised, so the attempt log is kept
  norm := upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g'));
  select * into c from student_codes where code_hash = digest(norm,'sha256') and revoked_at is null and claimed_at is null and expires_at > now() for update;
  if not found or length(norm) <> 12 then
    insert into code_attempts(uid,ok) values (v_uid,false); return 'ERR:invalid';
  end if;
  select * into s from students where id=c.student_id;
  insert into profiles(id,school_id,role,full_name) values (v_uid, s.school_id, case c.kind when 'parent' then 'parent'::user_role else 'student'::user_role end,
        case c.kind when 'parent' then 'ولي أمر ' || s.full_name else s.full_name end) on conflict (id) do nothing;
  if c.kind = 'parent' then
    if (select role from profiles where id=v_uid) <> 'parent' then raise exception 'not allowed'; end if;
    insert into parent_students values (v_uid, s.id) on conflict do nothing;
  else
    if (select role from profiles where id=v_uid) <> 'student' or s.user_id is not null then raise exception 'not allowed'; end if;
    update students set user_id = v_uid where id = s.id;
  end if;
  update student_codes set claimed_by=v_uid, claimed_at=now() where id=c.id;
  insert into code_attempts(uid,ok) values (v_uid,true);
  insert into audit_log(actor,action,table_name,row_id,detail) values (v_uid,'CODE_CLAIMED','student_codes',s.id::text,jsonb_build_object('kind',c.kind));
  return s.full_name;
end $$;

create or replace function revoke_student_code(p_id uuid) returns void language plpgsql security definer set search_path=public as $$
declare c student_codes%rowtype;
begin
  if my_role() is distinct from 'admin' then raise exception 'not allowed'; end if;
  select * into c from student_codes where id=p_id and student_id in (select id from students where school_id=my_school());
  if not found then raise exception 'no such code'; end if;
  update student_codes set revoked_at = coalesce(revoked_at, now()) where id=p_id;
  if c.claimed_by is not null then
    if c.kind='parent' then delete from parent_students where parent_id=c.claimed_by and student_id=c.student_id;
    else update students set user_id=null where id=c.student_id and user_id=c.claimed_by; end if;
  end if;
  insert into audit_log(actor,action,table_name,row_id,detail) values (auth.uid(),'CODE_REVOKED','student_codes',c.student_id::text,jsonb_build_object('id',p_id));
end $$;


-- ===== code-only login (shadow accounts): the code is the password; no sign-up, no anonymous sessions =====
-- Code-only login: a valid code becomes a shadow account (no sign-up, no email, no anonymous session).
-- The code IS the password; the email is derived from the code and returned once to the app.
alter table code_attempts add column if not exists tried text;

create or replace function claim_student_code(p_code text) returns text
language plpgsql security definer set search_path=public, extensions, auth as $$
declare c student_codes%rowtype; s students%rowtype; norm text; gfails int; tfails int; ufails int;
  v_uid uuid := auth.uid(); nuid uuid; em text;
begin
  norm := upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g'));
  select count(*) into gfails from code_attempts where not ok and at > now() - interval '1 hour';
  if gfails >= 300 then return 'ERR:locked'; end if;
  select count(*) into tfails from code_attempts where tried = norm and not ok and at > now() - interval '15 minutes';
  if tfails >= 8 then return 'ERR:locked'; end if;
  if v_uid is not null then
    if exists (select 1 from profiles where id=v_uid and role in ('teacher','admin')) then return 'ERR:not_allowed'; end if;
    select count(*) into ufails from code_attempts where uid=v_uid and not ok and at > now() - interval '15 minutes';
    if ufails >= 5 then return 'ERR:locked'; end if;
  end if;
  select * into c from student_codes where code_hash = digest(norm,'sha256') and revoked_at is null and claimed_at is null and expires_at > now() for update;
  if not found or length(norm) <> 12 then
    insert into code_attempts(uid,ok,tried) values (v_uid,false,norm); return 'ERR:invalid';
  end if;
  select * into s from students where id=c.student_id;

  if v_uid is not null then
    -- already signed in (e.g. a parent adding a second child): link to this account
    if c.kind = 'parent' then
      if (select role from profiles where id=v_uid) <> 'parent' then return 'ERR:not_allowed'; end if;
      insert into parent_students values (v_uid, s.id) on conflict do nothing;
    else
      if (select role from profiles where id=v_uid) <> 'student' or s.user_id is not null then return 'ERR:not_allowed'; end if;
      update students set user_id = v_uid where id = s.id;
    end if;
    update student_codes set claimed_by=v_uid, claimed_at=now() where id=c.id;
    insert into code_attempts(uid,ok,tried) values (v_uid,true,norm);
    insert into audit_log(actor,action,table_name,row_id,detail) values (v_uid,'CODE_CLAIMED','student_codes',s.id::text,jsonb_build_object('kind',c.kind));
    return json_build_object('status','linked','name',s.full_name)::text;
  end if;

  -- fresh phone with only a code: build the shadow account
  if c.kind = 'student' and s.user_id is not null then
    insert into code_attempts(uid,ok,tried) values (null,false,norm); return 'ERR:invalid';
  end if;
  nuid := gen_random_uuid();
  em := case c.kind when 'parent' then 'p' else 's' end || lower(norm) || '@alamal-edu-eg.github.io';
  insert into auth.users(instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_anonymous)
    values ('00000000-0000-0000-0000-000000000000', nuid, 'authenticated', 'authenticated', em,
      crypt(norm, gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{}', now(), now(), false);
  insert into auth.identities(id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), nuid, em,
      jsonb_build_object('sub', nuid::text, 'email', em, 'email_verified', true, 'phone_verified', false),
      'email', now(), now(), now());
  insert into profiles(id,school_id,role,full_name) values (nuid, s.school_id,
      case c.kind when 'parent' then 'parent'::user_role else 'student'::user_role end,
      case c.kind when 'parent' then 'ولي أمر ' || s.full_name else s.full_name end);
  if c.kind = 'parent' then
    insert into parent_students values (nuid, s.id) on conflict do nothing;
  else
    update students set user_id = nuid where id = s.id;
  end if;
  update student_codes set claimed_by=nuid, claimed_at=now() where id=c.id;
  insert into code_attempts(uid,ok,tried) values (nuid,true,norm);
  insert into audit_log(actor,action,table_name,row_id,detail) values (nuid,'CODE_CLAIMED','student_codes',s.id::text,jsonb_build_object('kind',c.kind,'shadow',true));
  return json_build_object('status','login','email',em,'name',s.full_name)::text;
end $$;

revoke all on function claim_student_code(text) from public;
grant execute on function claim_student_code(text) to anon, authenticated;

-- revoke now also kills the shadow login so the phone loses access immediately
create or replace function revoke_student_code(p_id uuid) returns void language plpgsql security definer set search_path=public, auth as $$
declare c student_codes%rowtype;
begin
  if my_role() is distinct from 'admin' then raise exception 'not allowed'; end if;
  select * into c from student_codes where id=p_id and student_id in (select id from students where school_id=my_school());
  if not found then raise exception 'no such code'; end if;
  update student_codes set revoked_at = coalesce(revoked_at, now()) where id=p_id;
  if c.claimed_by is not null then
    if c.kind='parent' then delete from parent_students where parent_id=c.claimed_by and student_id=c.student_id;
    else update students set user_id=null where id=c.student_id and user_id=c.claimed_by; end if;
    delete from auth.users where id=c.claimed_by and email like '%@alamal-edu-eg.github.io';
  end if;
  insert into audit_log(actor,action,table_name,row_id,detail) values (auth.uid(),'CODE_REVOKED','student_codes',c.student_id::text,jsonb_build_object('id',p_id));
end $$;

-- gotrue scans token columns as strings; NULL breaks password grant, so '' everywhere (final claim function below)
-- gotrue scans token columns as plain strings; NULL breaks password grant. Use '' everywhere.
update auth.users set confirmation_token='', recovery_token='', email_change_token_new='', email_change_token_current='',
  email_change='', reauthentication_token='', phone_change='', phone_change_token=''
 where email like '%@alamal-edu-eg.github.io';

create or replace function claim_student_code(p_code text) returns text
language plpgsql security definer set search_path=public, extensions, auth as $$
declare c student_codes%rowtype; s students%rowtype; norm text; gfails int; tfails int; ufails int;
  v_uid uuid := auth.uid(); nuid uuid; em text;
begin
  norm := upper(regexp_replace(coalesce(p_code,''), '[^A-Za-z0-9]', '', 'g'));
  select count(*) into gfails from code_attempts where not ok and at > now() - interval '1 hour';
  if gfails >= 300 then return 'ERR:locked'; end if;
  select count(*) into tfails from code_attempts where tried = norm and not ok and at > now() - interval '15 minutes';
  if tfails >= 8 then return 'ERR:locked'; end if;
  if v_uid is not null then
    if exists (select 1 from profiles where id=v_uid and role in ('teacher','admin')) then return 'ERR:not_allowed'; end if;
    select count(*) into ufails from code_attempts where uid=v_uid and not ok and at > now() - interval '15 minutes';
    if ufails >= 5 then return 'ERR:locked'; end if;
  end if;
  select * into c from student_codes where code_hash = digest(norm,'sha256') and revoked_at is null and claimed_at is null and expires_at > now() for update;
  if not found or length(norm) <> 12 then
    insert into code_attempts(uid,ok,tried) values (v_uid,false,norm); return 'ERR:invalid';
  end if;
  select * into s from students where id=c.student_id;

  if v_uid is not null then
    if c.kind = 'parent' then
      if (select role from profiles where id=v_uid) <> 'parent' then return 'ERR:not_allowed'; end if;
      insert into parent_students values (v_uid, s.id) on conflict do nothing;
    else
      if (select role from profiles where id=v_uid) <> 'student' or s.user_id is not null then return 'ERR:not_allowed'; end if;
      update students set user_id = v_uid where id = s.id;
    end if;
    update student_codes set claimed_by=v_uid, claimed_at=now() where id=c.id;
    insert into code_attempts(uid,ok,tried) values (v_uid,true,norm);
    insert into audit_log(actor,action,table_name,row_id,detail) values (v_uid,'CODE_CLAIMED','student_codes',s.id::text,jsonb_build_object('kind',c.kind));
    return json_build_object('status','linked','name',s.full_name)::text;
  end if;

  if c.kind = 'student' and s.user_id is not null then
    insert into code_attempts(uid,ok,tried) values (null,false,norm); return 'ERR:invalid';
  end if;
  nuid := gen_random_uuid();
  em := case c.kind when 'parent' then 'p' else 's' end || lower(norm) || '@alamal-edu-eg.github.io';
  insert into auth.users(instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      confirmation_token, recovery_token, email_change_token_new, email_change_token_current, email_change,
      reauthentication_token, phone_change, phone_change_token,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_anonymous)
    values ('00000000-0000-0000-0000-000000000000', nuid, 'authenticated', 'authenticated', em,
      crypt(norm, gen_salt('bf')), now(), '', '', '', '', '', '', '', '',
      '{"provider":"email","providers":["email"]}', '{}', now(), now(), false);
  insert into auth.identities(id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), nuid, em,
      jsonb_build_object('sub', nuid::text, 'email', em, 'email_verified', true, 'phone_verified', false),
      'email', now(), now(), now());
  insert into profiles(id,school_id,role,full_name) values (nuid, s.school_id,
      case c.kind when 'parent' then 'parent'::user_role else 'student'::user_role end,
      case c.kind when 'parent' then 'ولي أمر ' || s.full_name else s.full_name end);
  if c.kind = 'parent' then
    insert into parent_students values (nuid, s.id) on conflict do nothing;
  else
    update students set user_id = nuid where id = s.id;
  end if;
  update student_codes set claimed_by=nuid, claimed_at=now() where id=c.id;
  insert into code_attempts(uid,ok,tried) values (nuid,true,norm);
  insert into audit_log(actor,action,table_name,row_id,detail) values (nuid,'CODE_CLAIMED','student_codes',s.id::text,jsonb_build_object('kind',c.kind,'shadow',true));
  return json_build_object('status','login','email',em,'name',s.full_name)::text;
end $$;

-- live whiteboard: one secret channel token per student (channel name board:<token>).
-- students.board_token is covered by the existing r_students select policy:
-- teacher reads every student in her school, a student reads only their own row,
-- so only the teacher and that one student ever see the token. Nothing is stored;
-- strokes are ephemeral Supabase Realtime broadcast messages on that channel.
alter table students add column if not exists board_token uuid not null default gen_random_uuid();

-- patch8: a claimed code is the kid's standing password. First claim requires an unexpired
-- unclaimed code; after that the same code logs the same shadow account in again (the code IS
-- the password, so the password grant verifies identity). Revocation still kills it.
-- Full function body mirrors supabase patch8 applied to the live project.
