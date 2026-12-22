-- Durable background push for chat messages and social activity.
-- FCM delivery is handled by the pulse-push Edge Function.

create table if not exists pulse_private.push_activity_outbox (
  id bigint generated always as identity primary key,
  event_id uuid not null references pulse_private.activity_events(id) on delete cascade,
  recipient_id uuid not null references public.pulse_profiles(id) on delete cascade,
  kind text not null,
  state text not null default 'pending' check (state in ('pending','leased','done','failed')),
  attempts integer not null default 0,
  available_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique(event_id, recipient_id)
);
create index if not exists pulse_push_activity_available
  on pulse_private.push_activity_outbox(state, available_at);
alter table pulse_private.push_activity_outbox enable row level security;
revoke all on pulse_private.push_activity_outbox from public, anon, authenticated;
grant all on pulse_private.push_activity_outbox to service_role;
grant usage, select on sequence pulse_private.push_activity_outbox_id_seq to service_role;

create or replace function pulse_private.enqueue_activity_push()
returns trigger language plpgsql security definer set search_path='' as $$
declare allowed boolean := true;
begin
  if new.actor_id = new.recipient_id then return new; end if;
  select case
    when new.kind = 'like' then coalesce(s.likes, true)
    when new.kind = 'comment' then coalesce(s.comments, true)
    when new.kind in ('follow','follow_request') then coalesce(s.follows, true)
    when new.kind like 'mention%' or new.kind = 'community_tag' then coalesce(s.mentions, true)
    when new.kind = 'publish' then coalesce(s.following, true)
    else false
  end into allowed
  from (select 1) seed
  left join pulse_private.activity_settings s on s.user_id = new.recipient_id;
  if coalesce(allowed,false) then
    insert into pulse_private.push_activity_outbox(event_id,recipient_id,kind)
    values(new.id,new.recipient_id,new.kind)
    on conflict(event_id,recipient_id) do nothing;
  end if;
  return new;
end $$;
revoke all on function pulse_private.enqueue_activity_push() from public,anon,authenticated;
drop trigger if exists pulse_activity_push_enqueue on pulse_private.activity_events;
create trigger pulse_activity_push_enqueue after insert on pulse_private.activity_events
for each row execute function pulse_private.enqueue_activity_push();

create or replace function pulse_private.push_activity_claim()
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
  update pulse_private.push_activity_outbox
    set state='failed'
    where state='leased' and attempts>=5 and available_at<=now();
  with candidates as (
    select id from pulse_private.push_activity_outbox
    where state in ('pending','leased') and available_at<=now() and attempts<5
    order by id for update skip locked limit 30
  ), claimed as (
    update pulse_private.push_activity_outbox o
    set state='leased', attempts=attempts+1, available_at=now()+interval '2 minutes'
    from candidates c where o.id=c.id returning o.*
  )
  select coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object(
    'tokens',(select coalesce(jsonb_agg(d.token),'[]'::jsonb)
      from pulse_private.push_devices d where d.user_id=c.recipient_id)
  )), '[]'::jsonb) into result from claimed c;
  return result;
end $$;
revoke all on function pulse_private.push_activity_claim() from public,anon,authenticated;
grant execute on function pulse_private.push_activity_claim() to service_role;
create or replace function public.pulse_push_activity_claim()
returns jsonb language sql security invoker set search_path='' as $$
  select pulse_private.push_activity_claim()
$$;
revoke all on function public.pulse_push_activity_claim() from public,anon,authenticated;
grant execute on function public.pulse_push_activity_claim() to service_role;

create or replace function pulse_private.push_activity_finish(p_id bigint,p_success boolean)
returns void language sql security definer set search_path='' as $$
  update pulse_private.push_activity_outbox
  set state=case when p_success then 'done' when attempts>=5 then 'failed' else 'pending' end,
      available_at=now()+interval '1 minute'
  where id=p_id
$$;
revoke all on function pulse_private.push_activity_finish(bigint,boolean) from public,anon,authenticated;
grant execute on function pulse_private.push_activity_finish(bigint,boolean) to service_role;
create or replace function public.pulse_push_activity_finish(p_id bigint,p_success boolean)
returns void language sql security invoker set search_path='' as $$
  select pulse_private.push_activity_finish(p_id,p_success)
$$;
revoke all on function public.pulse_push_activity_finish(bigint,boolean) from public,anon,authenticated;
grant execute on function public.pulse_push_activity_finish(bigint,boolean) to service_role;
