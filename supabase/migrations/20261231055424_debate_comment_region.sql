alter table public.parenting_comments add column region_name text;

-- Store only the public community label, never the verified dong or coordinates.
create function private.set_debate_region() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  select c.full_name into new.region_name
  from public.user_neighborhoods n
  join public.community_districts d using (district)
  join public.communities c on c.id=d.community_id
  where n.user_id=new.author_id
  order by n.verified_at desc,n.district limit 1;
  return new;
end $$;
revoke all on function private.set_debate_region() from public,anon,authenticated;
create trigger set_debate_region before insert on public.parenting_comments
for each row execute function private.set_debate_region();

update public.parenting_comments p set region_name=(
  select c.full_name from public.user_neighborhoods n
  join public.community_districts d using (district)
  join public.communities c on c.id=d.community_id
  where n.user_id=p.author_id
  order by n.verified_at desc,n.district limit 1
) where p.region_name is null;
