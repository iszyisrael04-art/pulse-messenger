-- Pulse feature update: comment likes and scoped reward codes.
begin;

create table if not exists public.pulse_social_comment_likes (
 comment_id uuid not null references public.pulse_social_comments(id) on delete cascade,
 user_id uuid not null references public.pulse_profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(comment_id,user_id)
);
create index if not exists social_comment_likes_user on public.pulse_social_comment_likes(user_id,comment_id);
alter table public.pulse_social_comment_likes enable row level security;
revoke all on public.pulse_social_comment_likes from public,anon,authenticated;
drop policy if exists social_comment_likes_read on public.pulse_social_comment_likes;
create policy social_comment_likes_read on public.pulse_social_comment_likes for select to authenticated
 using(user_id=auth.uid() or exists(select 1 from public.pulse_social_comments c
  where c.id=comment_id and c.deleted_at is null and pulse_private.social_read(c.post_id)));
grant select on public.pulse_social_comment_likes to authenticated;

create or replace function pulse_private.social_comments(p_post uuid,p_before timestamptz,p_cursor uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not pulse_private.social_read(p_post) then raise exception 'Post unavailable'; end if;
 if (p_before is null)<>(p_cursor is null) then raise exception 'Invalid cursor'; end if;
 return coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc,q.id desc) from (
  select c.id,c.author_id,c.body,c.created_at,p.display_name,p.username,p.avatar_path,
   (select count(*) from public.pulse_social_comment_likes l where l.comment_id=c.id) as likes,
   exists(select 1 from public.pulse_social_comment_likes l where l.comment_id=c.id and l.user_id=auth.uid()) as liked
  from public.pulse_social_comments c join public.pulse_profiles p on p.id=c.author_id
  where c.post_id=p_post and c.deleted_at is null and not pulse_private.social_blocked(c.author_id)
   and (p_before is null or (c.created_at,c.id)<(p_before,p_cursor))
  order by c.created_at desc,c.id desc limit 30
 ) q),'[]'::jsonb);
end $$;

create or replace function pulse_private.social_comment_like(p_comment uuid,p_enabled boolean)
returns void language plpgsql security definer set search_path='' as $$
declare post uuid;
begin
 perform pulse_private.social_rate('comment_like',300,60);
 if p_comment is null or p_enabled is null then raise exception 'Invalid comment'; end if;
 select c.post_id into post from public.pulse_social_comments c
 where c.id=p_comment and c.deleted_at is null and not pulse_private.social_blocked(c.author_id);
 if post is null or not pulse_private.social_read(post) then raise exception 'Comment unavailable'; end if;
 if p_enabled then
  insert into public.pulse_social_comment_likes(comment_id,user_id) values(p_comment,auth.uid()) on conflict do nothing;
 else
  delete from public.pulse_social_comment_likes where comment_id=p_comment and user_id=auth.uid();
 end if;
end $$;
create or replace function public.pulse_social_comment_like(p_comment uuid,p_enabled boolean)
returns void language sql security invoker set search_path='' as $$
 select pulse_private.require_active();
 select pulse_private.social_comment_like(p_comment,p_enabled);
$$;
revoke all on function pulse_private.social_comment_like(uuid,boolean),public.pulse_social_comment_like(uuid,boolean) from public,anon,authenticated;
grant execute on function pulse_private.social_comment_like(uuid,boolean),public.pulse_social_comment_like(uuid,boolean) to authenticated;

alter table pulse_private.reward_codes add column if not exists description text not null default '';
alter table pulse_private.reward_codes add column if not exists audience text not null default 'public' check(audience in('public','private'));
create table if not exists pulse_private.reward_code_recipients(
 code_id uuid not null references pulse_private.reward_codes(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(code_id,user_id)
);
create index if not exists reward_recipients_user on pulse_private.reward_code_recipients(user_id,code_id);
alter table pulse_private.reward_code_recipients enable row level security;
revoke all on pulse_private.reward_code_recipients from public,anon,authenticated;
drop policy if exists deny_clients on pulse_private.reward_code_recipients;
create policy deny_clients on pulse_private.reward_code_recipients for all to authenticated using(false) with check(false);

create or replace function pulse_private.staff_rewards(p_action text,p_data jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 owner boolean; target uuid; code text; cid uuid; days integer; kind text;
 amount integer; uses integer; reward_days integer; desc_text text;
 audience_value text; recipient_names text[]; recipient_count integer;
begin
 perform pulse_private.require_active();
 if not pulse_private.is_admin() then raise exception 'Administrator required'; end if;
 owner=exists(select 1 from pulse_private.staff_owners where user_id=auth.uid());
 if p_action='overview' then
  return jsonb_build_object(
   'owner',owner,
   'administrators',(select jsonb_agg(jsonb_build_object('id',p.id,'username',p.username,
    'owner',exists(select 1 from pulse_private.staff_owners where user_id=p.id)))
    from public.pulse_profiles p join pulse_private.admins a on a.user_id=p.id),
   'codes',coalesce((select jsonb_agg(to_jsonb(x)) from (
    select c.id,c.kind,c.amount,c.max_uses,c.uses,c.expires_at,c.reward_days,c.disabled,
     c.description,c.audience,
     coalesce((select jsonb_agg(p.username order by p.username)
      from pulse_private.reward_code_recipients rr join public.pulse_profiles p on p.id=rr.user_id
      where rr.code_id=c.id),'[]'::jsonb) as recipients
    from pulse_private.reward_codes c order by c.created_at desc limit 100
   ) x),'[]'::jsonb));
 end if;
 if p_action in('grant_admin','remove_admin') then
  if not owner then raise exception 'Only the owner can choose administrators'; end if;
  select id into target from public.pulse_profiles where username=lower(trim(leading '@' from p_data->>'username'));
  if target is null then raise exception 'Username not found'; end if;
  if exists(select 1 from pulse_private.staff_owners where user_id=target) then raise exception 'Owner access cannot be changed here'; end if;
  if p_action='grant_admin' then insert into pulse_private.admins values(target) on conflict do nothing;
  else delete from pulse_private.admins where user_id=target; end if;
 elsif p_action='create' then
  perform pulse_private.social_rate('reward_create',10,3600);
  days=(p_data->>'days')::integer; reward_days=(p_data->>'reward_days')::integer;
  kind=p_data->>'kind'; amount=(p_data->>'amount')::integer; uses=(p_data->>'max_uses')::integer;
  desc_text=trim(coalesce(p_data->>'description',''));
  audience_value=coalesce(nullif(p_data->>'audience',''),
   case when coalesce((p_data->>'public')::boolean,false) then 'public' else 'private' end);
  if days is null or days not between 1 and 365 or reward_days is null or reward_days not between 1 and 365
   or kind is null or kind not in('coins','views') or amount is null or amount not between 1 and 100000
   or uses is null or uses not between 1 and 1000 or length(desc_text)>300
   or audience_value not in('public','private') then raise exception 'Invalid reward limits or description'; end if;
  recipient_names=array(select distinct lower(trim(leading '@' from x))
   from jsonb_array_elements_text(coalesce(p_data->'recipients','[]'::jsonb)) as t(x)
   where length(trim(leading '@' from x))>0);
  if audience_value='private' then
   if coalesce(array_length(recipient_names,1),0)=0 then raise exception 'Choose at least one recipient for a private code'; end if;
   select count(distinct p.id) into recipient_count from public.pulse_profiles p where p.username=any(recipient_names);
   if recipient_count<>array_length(recipient_names,1) then raise exception 'One or more tagged Pulse usernames could not be found'; end if;
   if uses>recipient_count then raise exception 'Maximum uses cannot exceed the number of tagged recipients'; end if;
  elsif coalesce(array_length(recipient_names,1),0)>0 then raise exception 'Public codes cannot have a private recipient list'; end if;
  code=upper(encode(extensions.gen_random_bytes(12),'hex'));
  insert into pulse_private.reward_codes(code_hash,kind,amount,max_uses,expires_at,reward_days,created_by,description,audience)
   values(encode(extensions.digest(code,'sha256'),'hex'),kind,amount,uses,clock_timestamp()+make_interval(days=>days),
    reward_days,auth.uid(),desc_text,audience_value) returning id into cid;
  if audience_value='private' then
   insert into pulse_private.reward_code_recipients(code_id,user_id)
   select cid,p.id from public.pulse_profiles p where p.username=any(recipient_names);
  else
   insert into pulse_private.reward_announcements(code_id,code) values(cid,code);
  end if;
 elsif p_action='disable' then
  update pulse_private.reward_codes set disabled=true where id=(p_data->>'id')::uuid;
 else raise exception 'Unknown action'; end if;
 insert into pulse_private.control_audit(staff_id,action,detail) values(auth.uid(),'rewards_'||p_action,p_data-'code');
 return jsonb_build_object('saved',true,'code',code,'id',cid);
end $$;

create or replace function pulse_private.claim_reward(p_code text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare r pulse_private.reward_codes; sku text;
begin
 perform pulse_private.require_active(); perform pulse_private.social_rate('reward_claim',5,60);
 if p_code is null or length(p_code)>100 then raise exception 'Invalid code'; end if;
 select * into r from pulse_private.reward_codes where code_hash=encode(extensions.digest(upper(trim(p_code)),'sha256'),'hex') for update;
 if r.id is null or r.disabled or r.expires_at<=clock_timestamp() or r.uses>=r.max_uses then raise exception 'Code unavailable or expired'; end if;
 if r.audience='private' and not exists(select 1 from pulse_private.reward_code_recipients where code_id=r.id and user_id=auth.uid()) then
  raise exception 'Code unavailable or expired';
 end if;
 if exists(select 1 from pulse_private.reward_redemptions where code_id=r.id and user_id=auth.uid()) then raise exception 'Code already redeemed'; end if;
 insert into pulse_private.reward_redemptions(code_id,user_id) values(r.id,auth.uid());
 if r.kind='coins' then
  insert into pulse_private.wallets(user_id,coins,promo_coins) values(auth.uid(),r.amount,r.amount)
   on conflict(user_id) do update set coins=pulse_private.wallets.coins+excluded.coins,promo_coins=pulse_private.wallets.promo_coins+excluded.promo_coins;
 else
  sku='reward_'||r.id::text;
  insert into pulse_private.creator_products values(sku,'Promotional views',1,'once',r.amount) on conflict do nothing;
  insert into pulse_private.creator_purchases(user_id,sku,provider,receipt,usd_cents,ends_at)
   values(auth.uid(),sku,'admin-reward',r.id::text||':'||auth.uid()::text,0,clock_timestamp()+make_interval(days=>r.reward_days));
 end if;
 update pulse_private.reward_codes set uses=uses+1 where id=r.id;
 return jsonb_build_object('kind',r.kind,'amount',r.amount,'days',r.reward_days,
  'message',case when r.kind='coins' then 'Coins added. Promotional coins are not withdrawable.'
   else 'Promotion activated. Real viewers are counted; views are not guaranteed.' end);
end $$;

create or replace function pulse_private.reward_mail(p_seen uuid[])
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 perform pulse_private.require_active();
 if cardinality(p_seen)>50 then raise exception 'Too many acknowledgements'; end if;
 insert into pulse_private.reward_mail_reads select auth.uid(),id from pulse_private.reward_announcements
  where id=any(p_seen) on conflict do nothing;
 return jsonb_build_object(
  'unread',(select count(*) from pulse_private.reward_announcements a join pulse_private.reward_codes c on c.id=a.code_id
   where c.audience='public' and not c.disabled and c.expires_at>now() and c.uses<c.max_uses
    and not exists(select 1 from pulse_private.reward_mail_reads r where r.user_id=auth.uid() and r.announcement=a.id)),
  'items',coalesce((select jsonb_agg(x) from (
   select a.id,a.code,c.kind,c.amount,c.description,c.expires_at,a.created_at
   from pulse_private.reward_announcements a join pulse_private.reward_codes c on c.id=a.code_id
   where c.audience='public' and not c.disabled and c.expires_at>now() and c.uses<c.max_uses
   order by a.created_at desc limit 50
  ) x),'[]'::jsonb));
end $$;

commit;
