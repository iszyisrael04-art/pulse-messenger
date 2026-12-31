-- Add remotely managed event palettes without changing the existing logo RPC.
begin;

alter table public.pulse_event_branding
  add column if not exists theme_key text not null default 'pulse',
  add column if not exists primary_color text not null default '#00BFA6',
  add column if not exists secondary_color text not null default '#8C63EF',
  add column if not exists accent_color text not null default '#ED7858';

alter table public.pulse_event_branding
  add constraint pulse_event_branding_theme_key_check
    check (theme_key in ('pulse','christmas','new_year','valentine','custom')),
  add constraint pulse_event_branding_primary_color_check
    check (primary_color ~ '^#[0-9A-Fa-f]{6}$'),
  add constraint pulse_event_branding_secondary_color_check
    check (secondary_color ~ '^#[0-9A-Fa-f]{6}$'),
  add constraint pulse_event_branding_accent_color_check
    check (accent_color ~ '^#[0-9A-Fa-f]{6}$');

create function pulse_private.event_branding_theme(
  p_path text,
  p_title text,
  p_days integer,
  p_theme_key text,
  p_primary_color text,
  p_secondary_color text,
  p_accent_color text
) returns void
language plpgsql
security definer
set search_path=''
as $$
begin
  perform pulse_private.require_active();
  if not pulse_private.is_admin() then
    raise exception 'Administrator required';
  end if;
  if p_days is null or p_days not between 1 and 90
     or length(coalesce(p_title,'')) > 80
     or p_theme_key not in ('pulse','christmas','new_year','valentine','custom')
     or p_primary_color !~ '^#[0-9A-Fa-f]{6}$'
     or p_secondary_color !~ '^#[0-9A-Fa-f]{6}$'
     or p_accent_color !~ '^#[0-9A-Fa-f]{6}$' then
    raise exception 'Invalid event theme or duration';
  end if;
  if p_path is not null and not exists (
    select 1 from storage.objects
    where bucket_id='pulse-branding'
      and name=p_path
      and split_part(name,'/',1)=auth.uid()::text
      and metadata->>'mimetype' in ('image/png','image/jpeg','image/webp')
      and (metadata->>'size')::bigint between 1 and 2097152
  ) then
    raise exception 'Upload your event image first';
  end if;
  update public.pulse_event_branding
  set path=p_path,
      title=coalesce(p_title,''),
      until_at=clock_timestamp()+make_interval(days=>p_days),
      theme_key=p_theme_key,
      primary_color=upper(p_primary_color),
      secondary_color=upper(p_secondary_color),
      accent_color=upper(p_accent_color)
  where singleton;
  insert into pulse_private.control_audit(staff_id,action,detail)
  values(auth.uid(),'event_branding_theme',jsonb_build_object(
    'path',p_path,'days',p_days,'theme_key',p_theme_key,
    'primary_color',upper(p_primary_color),
    'secondary_color',upper(p_secondary_color),
    'accent_color',upper(p_accent_color)
  ));
end
$$;

create function public.pulse_event_branding_save_theme(
  p_path text,
  p_title text,
  p_days integer,
  p_theme_key text,
  p_primary_color text,
  p_secondary_color text,
  p_accent_color text
) returns void
language sql
security invoker
set search_path=''
as $$
  select pulse_private.event_branding_theme(
    p_path,p_title,p_days,p_theme_key,
    p_primary_color,p_secondary_color,p_accent_color
  )
$$;

revoke all on function pulse_private.event_branding_theme(text,text,integer,text,text,text,text),
  public.pulse_event_branding_save_theme(text,text,integer,text,text,text,text)
  from public,anon,authenticated;
grant execute on function pulse_private.event_branding_theme(text,text,integer,text,text,text,text),
  public.pulse_event_branding_save_theme(text,text,integer,text,text,text,text)
  to authenticated;

commit;
