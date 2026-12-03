-- one-time school setup (run in the dashboard SQL editor as the project owner)
insert into schools(name) values('منصة الأمل');
insert into subjects(school_id, name, icon) select sc.id, v.n, v.i from schools sc, (values ('حروفي','ar'),('أرقامي','num'),('ألواني','col'),('حيواناتي','ani')) as v(n,i);
insert into classes(school_id, name) select sc.id, v.n from schools sc, (values ('تأسيس ١'),('تأسيس ٢')) as v(n);
-- placeholder area names until Miss Amal gives her real zone list
insert into zones(school_id, name) select sc.id, v.n from schools sc, (values ('الشون'),('الجمهورية'),('المحطة'),('الأوقاف'),('سيجر')) as v(n);
