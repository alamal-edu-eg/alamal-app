create temp table res(n serial, line text);
create function pg_temp.chk(name text, uid uuid, who text, q text) returns void language plpgsql as $f$
declare n bigint; msg text;
begin
  if who='anon' then set local role anon; else set local role authenticated; end if;
  perform set_config('request.jwt.claims', json_build_object('sub',uid,'role',who)::text, true);
  perform set_config('request.jwt.claim.sub', coalesce(uid::text,''), true);
  begin
    if q ilike 'select%' then execute 'select count(*) from ('||q||') z' into n; else execute q; get diagnostics n = row_count; end if;
    msg := n::text;
  exception when others then msg := 'ERR: '||left(sqlerrm,60);
  end;
  reset role;
  insert into pg_temp.res(line) values (name||' => '||msg);
end $f$;
do $$
declare A uuid:='00000000-0000-0000-0000-0000000000a1'; P1 uuid:='00000000-0000-0000-0000-0000000000b1'; P2 uuid:='00000000-0000-0000-0000-0000000000b2';
 ST uuid:='00000000-0000-0000-0000-0000000000c1'; X uuid:='00000000-0000-0000-0000-0000000000d1';
 sc uuid:='00000000-0000-0000-0000-0000000000e0'; s1 uuid:='00000000-0000-0000-0000-0000000000e1'; s2 uuid:='00000000-0000-0000-0000-0000000000e2';
 v1 uuid:='00000000-0000-0000-0000-0000000000f1'; v2 uuid:='00000000-0000-0000-0000-0000000000f2'; sub uuid:='00000000-0000-0000-0000-0000000000a9';
 txt text; Xp uuid:='00000000-0000-0000-0000-0000000000d2'; Yp uuid:='00000000-0000-0000-0000-0000000000d3'; Zp uuid:='00000000-0000-0000-0000-0000000000d4'; code1 text; code2 text; code3 text; code4 text;
begin
 insert into auth.users(id,email) select u,'fake'||substr(u::text,35)||'@test.invalid' from unnest(array[A,P1,P2,ST,X]) u;
 insert into schools(id,name) values(sc,'TEST');
 insert into profiles(id,school_id,role,full_name) values(A,sc,'teacher','Miss Amal Test'),(P1,sc,'parent','Parent One'),(P2,sc,'parent','Parent Two'),(ST,sc,'student','Student One');
 insert into students(id,school_id,full_name,user_id) values(s1,sc,'Kid One',ST),(s2,sc,'Kid Two',null);
 insert into parent_students values(P1,s1),(P2,s2);
 insert into subjects(id,school_id,name) values(sub,sc,'Math');
 insert into fee_plans(student_id,monthly_piastres,due_day,start_month) values(s1,40000,5,(date_trunc('month',now())-interval '3 months')::date),(s2,50000,5,date_trunc('month',now())::date);
 insert into fee_payments(student_id,amount_piastres,method,client_token,created_by) values(s1,20000,'cash',gen_random_uuid(),A),(s2,10000,'cash',gen_random_uuid(),A);
 insert into sessions(id,school_id,student_id,teacher_id,starts_at,trip_status) values(v1,sc,s1,A,now(),'on_way'),(v2,sc,s2,A,now(),'scheduled');
 insert into session_locations values(v1,30.97,31.16);
 insert into attempts(student_id,game,correct,total,stars) values(s1,'g',3,5,2),(s2,'g',1,5,1);
 insert into questions(school_id,subject_id,prompt,options,correct_index) values(sc,sub,'q?',array['a','b'],0);
 insert into attendance values(s1,current_date,'present'),(s2,current_date,'present');

 -- ===== student code tests =====
 -- the child's own account link rows from setup are not used here; X, Y, Z are fresh phones
 perform pg_temp.chk('Parent makes code (want ERR)',P1,'authenticated',format('select create_student_code(%L,%L)',s1,'parent'));
 perform pg_temp.chk('Student makes code (want ERR)',ST,'authenticated',format('select create_student_code(%L,%L)',s1,'parent'));
 perform pg_temp.chk('Miss Amal bad kind (want ERR)',A,'authenticated',format('select create_student_code(%L,%L)',s1,'admin'));
 perform pg_temp.chk('Miss Amal unknown student (want ERR)',A,'authenticated',format('select create_student_code(%L,%L)',gen_random_uuid(),'parent'));
 set local role authenticated; perform set_config('request.jwt.claims', json_build_object('sub',A,'role','authenticated')::text, true);
 code1 := create_student_code(s1,'parent'); code2 := create_student_code(s1,'parent'); code3 := create_student_code(s2,'parent'); code4 := create_student_code(s1,'student');
 reset role;
 insert into pg_temp.res(line) values ('Code format XXXX-XXXX-XXXX (want 14 chars) => '||length(code1));
 perform pg_temp.chk('Plain code not stored (want 0)',A,'authenticated',format('select * from student_codes where code_hash = convert_to(%L, %L)',code1,'UTF8'));
 perform pg_temp.chk('Miss Amal lists codes (want 4)',A,'authenticated','select id,student_id,kind,expires_at from student_codes');
 perform pg_temp.chk('Miss Amal reads hash column (want ERR)',A,'authenticated','select code_hash from student_codes');
 perform pg_temp.chk('Parent lists codes (want 0)',P1,'authenticated','select id from student_codes');
 perform pg_temp.chk('Fourth open code for same child (want ERR)',A,'authenticated',format('select create_student_code(%L,%L)',s1,'parent'));
 perform pg_temp.chk('Not signed in redeem (want ERR)',null,'anon',format('select redeem_student_code(%L)',code1));
 perform pg_temp.chk('Miss Amal redeems (want ERR)',A,'authenticated',format('select redeem_student_code(%L)',code1));
 -- X is a fresh phone, tries wrong codes
 insert into auth.users(id,email) values (Xp,'phone1@test.invalid'),(Yp,'phone2@test.invalid'),(Zp,'phone3@test.invalid');
 perform pg_temp.chk('Phone X wrong code 1 (want 1 = rejected)',Xp,'authenticated',format('select 1 where redeem_student_code(%L) like %L','AAAA-BBBB-CCCC','ERR:%'));
 perform pg_temp.chk('Phone X wrong code 2 (want 1 = rejected)',Xp,'authenticated',format('select 1 where redeem_student_code(%L) like %L','AAAA-BBBB-CCCD','ERR:%'));
 perform pg_temp.chk('Phone X short code (want 1 = rejected)',Xp,'authenticated',format('select 1 where redeem_student_code(%L) like %L','ABC','ERR:%'));
 perform pg_temp.chk('Phone X empty code (want 1 = rejected)',Xp,'authenticated',format('select 1 where redeem_student_code(%L) like %L','','ERR:%'));
 perform pg_temp.chk('Phone X wrong code 5 (want 1 = rejected)',Xp,'authenticated',format('select 1 where redeem_student_code(%L) like %L','AAAA-BBBB-CCCE','ERR:%'));
 perform pg_temp.chk('Phone X 6th try with the CORRECT code is locked (want 1 = rejected)',Xp,'authenticated',format('select 1 where redeem_student_code(%L) like %L',code1,'ERR:%'));
 perform pg_temp.chk('Locked phone sees nothing (want 0)',Xp,'authenticated','select * from students');
 -- Y redeems with lowercase and spaces
 perform pg_temp.chk('Phone Y redeems code (want 1)',Yp,'authenticated',format('select redeem_student_code(%L)',lower(replace(code1,'-',' '))));
 perform pg_temp.chk('Phone Y sees only its child (want 1)',Yp,'authenticated','select * from students');
 perform pg_temp.chk('Phone Y sees the right child (want 1)',Yp,'authenticated',format('select * from students where id=%L',s1));
 perform pg_temp.chk('Phone Y sees other child (want 0)',Yp,'authenticated',format('select * from students where id=%L',s2));
 perform pg_temp.chk('Phone Y sees child fee plan (want 1)',Yp,'authenticated','select * from fee_plans');
 perform pg_temp.chk('Phone Y writes a payment (want ERR)',Yp,'authenticated',format('insert into fee_payments(student_id,amount_piastres,method,client_token,created_by) values(%L,100,%L,gen_random_uuid(),%L)',s1,'cash',Yp));
 perform pg_temp.chk('Phone Y is parent role, no admin (want 0)',Yp,'authenticated',format('update profiles set role=%L where id=%L','admin',Yp));
 perform pg_temp.chk('Phone Y reads codes (want 0)',Yp,'authenticated','select id from student_codes');
 perform pg_temp.chk('Phone Y makes code (want ERR)',Yp,'authenticated',format('select create_student_code(%L,%L)',s1,'parent'));
 perform pg_temp.chk('Phone Z reuses the same code (want 1 = rejected)',Zp,'authenticated',format('select 1 where redeem_student_code(%L) like %L',code1,'ERR:%'));
 perform pg_temp.chk('Phone Z sees nothing (want 0)',Zp,'authenticated','select * from students');
 perform pg_temp.chk('Phone Y tries to link a 2nd child by code of s2 (works as 2nd child of same parent, want 1)',Yp,'authenticated',format('select redeem_student_code(%L)',code3));
 perform pg_temp.chk('Phone Y now sees 2 children (want 2)',Yp,'authenticated','select * from students');
 -- revoke
 perform pg_temp.chk('Parent revokes (want ERR)',P1,'authenticated',format('select revoke_student_code(%L)',gen_random_uuid()));
 perform pg_temp.chk('Miss Amal revokes the used code (want 2 rows)',A,'authenticated',format('select revoke_student_code(id) from student_codes where student_id=%L and kind=%L',s1,'parent'));
 perform pg_temp.chk('After revoke Phone Y loses child 1, keeps child 2 (want 1)',Yp,'authenticated','select * from students');
 perform pg_temp.chk('Revoked unused code cannot be used (want 1 = rejected)',Zp,'authenticated',format('select 1 where redeem_student_code(%L) like %L',code2,'ERR:%'));
 -- expired
 update student_codes set expires_at = now() - interval '1 minute' where code_hash = digest(replace(code4,'-',''),'sha256');
 perform pg_temp.chk('Expired child code (want 1 = rejected)',Zp,'authenticated',format('select 1 where redeem_student_code(%L) like %L',code4,'ERR:%'));
 perform pg_temp.chk('Audit has code events (want >=3)',A,'authenticated','select * from audit_log where action like ''CODE_%''');
 perform pg_temp.chk('Parent reads attempts table (want ERR)',P1,'authenticated','select * from code_attempts');

 select string_agg(n||'. '||line, E'\n' order by n) into txt from pg_temp.res;
 raise exception E'RESULTS\n%', txt;
end $$;
