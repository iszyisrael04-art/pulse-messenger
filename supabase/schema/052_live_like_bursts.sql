-- Store each tap burst as a counted, idempotent update and expose profile totals.
begin;
alter table pulse_private.live_likes
  add column if not exists like_count bigint not null default 1 check(like_count > 0);

create table if not exists pulse_private.live_like_events (
  session_id uuid not null references public.pulse_live_sessions on delete cascade,
  user_id uuid not null references public.pulse_profiles on delete cascade,
  event_id uuid not null,
  like_count integer not null check(like_count between 1 and 5000),
  created_at timestamptz not null default now(),
  primary key(session_id,user_id,event_id)
);
create index if not exists live_like_events_host_recent
  on pulse_private.live_like_events(session_id,created_at desc);
create table if not exists pulse_private.live_like_totals (
  host_id uuid primary key references public.pulse_profiles on delete cascade,
  like_count bigint not null default 0 check(like_count >= 0)
);
alter table pulse_private.live_like_events enable row level security;
alter table pulse_private.live_like_totals enable row level security;
revoke all on pulse_private.live_like_events,pulse_private.live_like_totals from public,anon,authenticated;

insert into pulse_private.live_like_totals(host_id,like_count)
select s.host_id,sum(l.like_count)::bigint
from pulse_private.live_likes l
join public.pulse_live_sessions s on s.id=l.session_id
group by s.host_id
on conflict(host_id) do nothing;

create or replace function pulse_private.live_tools(p_action text,p_session uuid,p_channel uuid,p_user uuid,p_data jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare s public.pulse_live_sessions; c pulse_private.live_controls; followers integer; minimum integer; mod boolean; pinned jsonb; until_time timestamptz; like_count integer; event_id uuid; event_rows integer; removed bigint;
begin
 perform pulse_private.require_active();
 select min_followers into minimum from pulse_private.live_policy where singleton;
 if p_action='policy' then return jsonb_build_object('min_followers',minimum);end if;
 if p_action='policy_save' then
  if not pulse_private.is_admin() then raise exception 'Staff required';end if;
  update pulse_private.live_policy set min_followers=(p_data->>'min_followers')::int where singleton;
  insert into pulse_private.control_audit(staff_id,action,detail) values(auth.uid(),'live_policy',p_data);
  return jsonb_build_object('saved',true);
 end if;
 if p_action='eligibility' then raise exception 'Channel LIVE has been removed. Go live from your personal account.';end if;
 if p_action='info' then select * into s from public.pulse_live_sessions where id=p_session;
 else select * into s from public.pulse_live_sessions where id=p_session for update;end if;
 if s.id is null or not pulse_private.live_read(p_session) then raise exception 'Live session unavailable';end if;
 mod=pulse_private.live_moderator(p_session);
 select * into c from pulse_private.live_controls where session_id=p_session;
 if p_action='info' then
  select jsonb_build_object('id',m.id,'body',m.body) into pinned from public.pulse_live_chat m where m.id=c.pinned_message and not m.hidden;
  select until_at into until_time from pulse_private.live_mutes where session_id=p_session and user_id=auth.uid() and until_at>now();
  return jsonb_build_object('chat_enabled',coalesce(c.chat_enabled,true),'slow_seconds',coalesce(c.slow_seconds,2),'pinned',pinned,'muted_until',until_time,'liked',exists(select 1 from pulse_private.live_likes where session_id=p_session and user_id=auth.uid()),'likes',coalesce((select sum(l.like_count) from pulse_private.live_likes l where l.session_id=p_session),0),'moderator',mod);
 end if;
 if s.status<>'live' or s.expires_at<=now() then raise exception 'Livestream ended';end if;
 if p_action='like' then
  if p_data->>'enabled'='false' then
   delete from pulse_private.live_likes where session_id=p_session and user_id=auth.uid() returning like_count into removed;
   if coalesce(removed,0)>0 then
    update pulse_private.live_like_totals set like_count=greatest(0,like_count-removed) where host_id=s.host_id;
   end if;
   return jsonb_build_object('saved',true);
  end if;
  like_count=coalesce((p_data->>'count')::integer,1);
  if like_count not between 1 and 5000 then raise exception 'LIVE like batch must be between 1 and 5000';end if;
  event_id=coalesce((p_data->>'event_id')::uuid,gen_random_uuid());
  insert into pulse_private.live_like_events(session_id,user_id,event_id,like_count)
   values(p_session,auth.uid(),event_id,like_count) on conflict(session_id,user_id,event_id) do nothing;
  get diagnostics event_rows=row_count;
  if event_rows=1 then
   insert into pulse_private.live_likes(session_id,user_id,like_count)
    values(p_session,auth.uid(),like_count)
    on conflict(session_id,user_id) do update set like_count=pulse_private.live_likes.like_count+excluded.like_count;
   insert into pulse_private.live_like_totals(host_id,like_count)
    values(s.host_id,like_count)
    on conflict(host_id) do update set like_count=pulse_private.live_like_totals.like_count+excluded.like_count;
  end if;
  return jsonb_build_object('saved',true,'count',like_count);
 end if;
 if not mod then raise exception 'Host required';end if;
 insert into pulse_private.live_controls(session_id) values(p_session) on conflict do nothing;
 if p_action='settings' then
  update pulse_private.live_controls set chat_enabled=coalesce((p_data->>'chat_enabled')::boolean,chat_enabled),slow_seconds=coalesce((p_data->>'slow_seconds')::integer,slow_seconds) where session_id=p_session;
 elsif p_action='pin' then
  if p_data->>'message' is not null and not exists(select 1 from public.pulse_live_chat where id=(p_data->>'message')::uuid and session_id=p_session and not hidden) then raise exception 'Comment unavailable';end if;
  update pulse_private.live_controls set pinned_message=(p_data->>'message')::uuid where session_id=p_session;
 elsif p_action='mute' then
  if p_user is null or p_user=s.host_id or pulse_private.channel_admin(s.channel_id) and exists(select 1 from public.pulse_channel_admins where channel_id=s.channel_id and user_id=p_user) then raise exception 'Cannot mute host or administrator';end if;
  if exists(select 1 from public.pulse_channels where id=s.channel_id and owner_id=p_user) then raise exception 'Cannot mute channel owner';end if;
  if coalesce((p_data->>'minutes')::integer,10) not between 1 and 1440 then raise exception 'Mute duration 1-1440 minutes';end if;
  insert into pulse_private.live_mutes values(p_session,p_user,now()+make_interval(mins=>coalesce((p_data->>'minutes')::integer,10))) on conflict(session_id,user_id) do update set until_at=excluded.until_at;
 elsif p_action='unmute' then delete from pulse_private.live_mutes where session_id=p_session and user_id=p_user;
 else raise exception 'Unknown live action';end if;
 return jsonb_build_object('saved',true);
end $$;

create or replace function pulse_private.profile_live_likes(p_user uuid)
returns bigint language plpgsql stable security definer set search_path='' as $$
declare target uuid:=coalesce(p_user,auth.uid());
begin
 perform pulse_private.require_active();
 if auth.uid() is null then raise exception 'Sign in required';end if;
 if target is null or pulse_private.social_blocked(target) or not pulse_private.social_creator_read(target) then
  raise exception 'Profile unavailable';
 end if;
 return coalesce((select like_count from pulse_private.live_like_totals where host_id=target),0);
end $$;
revoke all on function pulse_private.profile_live_likes(uuid) from public,anon,authenticated;
grant execute on function pulse_private.profile_live_likes(uuid) to authenticated;
create or replace function public.pulse_profile_live_likes(p_user uuid default null)
returns bigint language sql security invoker set search_path='' as $$
 select pulse_private.profile_live_likes(p_user)
$$;
revoke all on function public.pulse_profile_live_likes(uuid) from public,anon;
grant execute on function public.pulse_profile_live_likes(uuid) to authenticated;
commit;
