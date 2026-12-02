-- patch9: live lesson rooms (free public Jitsi) - the link sits on the session row,
-- so the existing r_sess/u_sess policies scope it to that student's parent and teacher.
alter table sessions add column if not exists live_link text;
