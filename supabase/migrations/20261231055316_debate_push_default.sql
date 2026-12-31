alter table private.push_preferences alter column debates set default true;
-- Backfill pre-launch preferences only. Registered debate clients keep their choice.
update private.push_preferences p set debates=true
where not debates and not exists (
  select from private.push_devices d where d.owner=p.owner and d.debate_capable
);
create or replace function public.community_push_settings_v2(p_install uuid, p_token text default null,
  p_comments boolean default null, p_replies boolean default null, p_remove boolean default false,p_debates boolean default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  u uuid := auth.uid();
  prefs private.push_preferences;
  g uuid;
begin
  if u is null then raise exception 'login required'; end if;
  -- Installation is a random local secret. Clear stale bindings even when
  -- the next account has not opted in or the last logout happened offline.
  delete from private.push_devices where installation=p_install and owner<>u;
  if p_comments is not null and p_replies is not null then
    insert into private.push_preferences as pref(owner,comments,replies,debates) values(u,p_comments,p_replies,coalesce(p_debates,true))
    on conflict(owner) do update set comments=p_comments,replies=p_replies,debates=coalesce(p_debates,pref.debates);
  end if;
  select * into prefs from private.push_preferences where owner=u;
  if p_remove then
    delete from private.push_devices where installation=p_install and owner=u;
  elsif p_token is not null then
    delete from private.push_devices where (installation=p_install or token=p_token)
      and (owner<>u or installation<>p_install);
    if prefs.comments or prefs.replies or prefs.debates then
      insert into private.push_devices(installation,owner,token,debate_capable) values(p_install,u,p_token,true)
      on conflict(installation) do update set token=p_token,debate_capable=true where push_devices.owner=u
      returning generation into g;
    end if;
  end if;
  if not (prefs.comments or prefs.replies or prefs.debates) then
    delete from private.push_devices where owner=u;
  end if;
  return jsonb_build_object('comments',prefs.comments,'replies',prefs.replies,'debates',coalesce(prefs.debates,true),'generation',g);
end $$;
