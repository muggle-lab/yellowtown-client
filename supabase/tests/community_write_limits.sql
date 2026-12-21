begin;
create temp table write_probe (n int);
create trigger probe after insert on write_probe for each row execute function private.enforce_write_limit('10 minutes','5');
do $$
declare u uuid := (select id from auth.users limit 1);
begin
 if u is null then u := gen_random_uuid(); insert into auth.users(id) values(u); end if;
 perform set_config('request.jwt.claim.sub',u::text,true);
 insert into write_probe select generate_series(1,5);
 begin
 insert into write_probe values(6);
 raise exception 'limit missing';
 exception when sqlstate 'PT429' then null;
 end;
 update private.community_write_limits set starts_at=now()-interval '11 minutes' where actor=u and action='write_probe';
 insert into write_probe values(7);
end $$;
select count(*) as expected_six from write_probe;
rollback;
