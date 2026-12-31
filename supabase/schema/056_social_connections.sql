-- TikTok-style follower and following lists. Additive; preserves existing relationships.
begin;
create or replace function pulse_private.social_connections(p_user uuid,p_mode text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if p_user is null or p_mode not in ('followers','following') then raise exception 'Invalid connection list'; end if;
 if pulse_private.social_blocked(p_user) then raise exception 'Profile unavailable'; end if;
 -- A private profile's connection lists are visible only to its owner or an accepted follower.
 if coalesce((select is_private from public.pulse_social_accounts where user_id=p_user),false)
    and auth.uid()<>p_user and not pulse_private.social_follows(p_user) then
   raise exception 'Follow this private account to view its connections';
 end if;
 if p_mode='followers' then
  select coalesce(jsonb_agg(jsonb_build_object(
   'id',p.id,'username',p.username,'display_name',p.display_name,'avatar_path',p.avatar_path,
   'follow_state',coalesce((select f.state from public.pulse_social_follows f where f.follower_id=auth.uid() and f.creator_id=p.id),'none')
  ) order by f.created_at desc),'[]'::jsonb) into result
  from public.pulse_social_follows f join public.pulse_profiles p on p.id=f.follower_id
  where f.creator_id=p_user and f.state='accepted' and not pulse_private.social_blocked(p.id);
 else
  select coalesce(jsonb_agg(jsonb_build_object(
   'id',p.id,'username',p.username,'display_name',p.display_name,'avatar_path',p.avatar_path,
   'follow_state',coalesce((select f.state from public.pulse_social_follows f where f.follower_id=auth.uid() and f.creator_id=p.id),'none')
  ) order by f.created_at desc),'[]'::jsonb) into result
  from public.pulse_social_follows f join public.pulse_profiles p on p.id=f.creator_id
  where f.follower_id=p_user and f.state='accepted' and not pulse_private.social_blocked(p.id);
 end if;
 return coalesce(result,'[]'::jsonb);
end $$;
create or replace function public.pulse_social_connections(p_user uuid,p_mode text)
returns jsonb language sql stable security invoker set search_path='' as $$
 select pulse_private.social_connections(p_user,p_mode)
$$;
revoke all on function pulse_private.social_connections(uuid,text) from public,anon,authenticated;
revoke all on function public.pulse_social_connections(uuid,text) from public,anon;
grant execute on function pulse_private.social_connections(uuid,text),public.pulse_social_connections(uuid,text) to authenticated;
commit;
