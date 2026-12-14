create or replace function public.verify_neighborhood(p_user uuid, p_district text, p_dong text, p_replace text default null)
returns public.user_neighborhoods language plpgsql security definer set search_path = '' as $$
declare
  v_community text;
  v_row public.user_neighborhoods;
begin
  perform pg_advisory_xact_lock(hashtextextended(p_user::text, 0));
  select community_id into v_community from public.community_districts where district = p_district;
  if v_community is null then
    raise exception 'unmapped district %', p_district using errcode = 'P0002';
  end if;
  if exists (select 1 from public.user_neighborhoods n
             join public.community_districts d on d.district = n.district
             where n.user_id = p_user and d.community_id = v_community) then
    raise exception 'community already verified' using errcode = 'P0001', hint = 'already_verified';
  elsif p_replace is not null then
    delete from public.user_neighborhoods where user_id = p_user and district = p_replace;
    if not found then
      raise exception 'neighborhood to replace not found' using errcode = 'P0002';
    end if;
  elsif (select count(*) from public.user_neighborhoods where user_id = p_user) >= 2 then
    raise exception 'neighborhood limit reached' using errcode = 'P0001', hint = 'limit';
  end if;
  insert into public.user_neighborhoods (user_id, district, dong_name)
  values (p_user, p_district, p_dong)
  returning * into v_row;
  return v_row;
end $$;
