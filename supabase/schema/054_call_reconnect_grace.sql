-- Give LiveKit participants a longer recovery window during brief network or OS pauses.
-- Keep the lease and stale-member threshold aligned so a reconnecting participant
-- is not marked left while the media SDK is still recovering.
begin;

create or replace function pulse_private.cleanup_call(p_call uuid)
returns void
language plpgsql
security definer
set search_path=''
as $$
declare
  c public.pulse_calls;
  joined int;
  ringing int;
begin
  select * into c from public.pulse_calls where id=p_call for update;
  if not found or c.status='ended' then return; end if;

  update public.pulse_call_members
    set state='missed'
    where call_id=p_call and state='ringing' and c.ring_deadline<=now();

  update public.pulse_call_members
    set state='left'
    where call_id=p_call and state='joined'
      and last_touch<now()-interval '180 seconds';

  update public.pulse_call_members cm
    set state='left'
    where cm.call_id=p_call and cm.state in ('ringing','joined')
      and not exists (
        select 1 from public.pulse_members m
        where m.chat_id=c.chat_id and m.user_id=cm.user_id
      );

  select
    count(*) filter(where state='joined'),
    count(*) filter(where state='ringing')
  into joined,ringing
  from public.pulse_call_members
  where call_id=p_call;

  if c.expires_at<=now() or joined=0 or (joined<2 and ringing=0) then
    update public.pulse_calls
      set status='ended',
          ended_at=now(),
          ended_reason=case when started_at is null then 'missed' else 'finished' end
      where id=p_call;
    update public.pulse_call_members
      set state=case when state='ringing' then 'missed' else 'left' end
      where call_id=p_call and state in ('ringing','joined');
  end if;
end
$$;

create or replace function pulse_private.call_accept(p_call uuid)
returns void
language plpgsql
security definer
set search_path=''
as $$
declare c public.pulse_calls;
begin
  if not pulse_private.is_call_member(p_call) then
    raise exception 'Call unavailable';
  end if;
  perform pulse_private.cleanup_call(p_call);
  select * into c from public.pulse_calls where id=p_call for update;
  if c.status='ended' or not pulse_private.is_member(c.chat_id) then
    raise exception 'Call ended';
  end if;
  if not exists (
    select 1 from public.pulse_call_members
    where call_id=p_call and user_id=auth.uid() and state in ('ringing','joined')
  ) then
    raise exception 'Invitation unavailable';
  end if;
  if exists (
    select 1
    from public.pulse_blocks b
    join public.pulse_call_members m on m.call_id=p_call and m.state='joined'
    where (b.user_id=auth.uid() and b.blocked_id=m.user_id)
       or (b.blocked_id=auth.uid() and b.user_id=m.user_id)
  ) then
    raise exception 'Unavailable contact';
  end if;
  update public.pulse_call_members
    set state='joined',last_touch=now()
    where call_id=p_call and user_id=auth.uid();
  update public.pulse_calls
    set status='active',
        started_at=coalesce(started_at,now()),
        expires_at=now()+interval '180 seconds'
    where id=p_call;
end
$$;

create or replace function pulse_private.call_state(p_call uuid,p_touch boolean)
returns jsonb
language plpgsql
security definer
set search_path=''
as $$
declare
  result jsonb;
  cid uuid;
begin
  if not pulse_private.is_call_member(p_call) then
    raise exception 'Call unavailable';
  end if;
  select chat_id into cid from public.pulse_calls where id=p_call;
  perform pulse_private.cleanup_call(p_call);

  if p_touch and pulse_private.is_member(cid) then
    if exists (
      select 1
      from public.pulse_blocks b
      join public.pulse_call_members m on m.call_id=p_call and m.state='joined'
      where (b.user_id=auth.uid() and b.blocked_id=m.user_id)
         or (b.blocked_id=auth.uid() and b.user_id=m.user_id)
    ) then
      perform pulse_private.call_leave(p_call,false);
    else
      update public.pulse_call_members
        set last_touch=now()
        where call_id=p_call and user_id=auth.uid() and state='joined';
      if found then
        update public.pulse_calls
          set expires_at=now()+interval '180 seconds'
          where id=p_call and status<>'ended';
      end if;
    end if;
  end if;

  select to_jsonb(c)||jsonb_build_object(
    'members',
    (select jsonb_agg(to_jsonb(m)) from public.pulse_call_members m where m.call_id=p_call)
  )
  into result
  from public.pulse_calls c
  where c.id=p_call;
  return result;
end
$$;

commit;
