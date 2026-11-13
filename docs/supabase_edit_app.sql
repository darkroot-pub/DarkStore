-- Lets a developer edit the listing of THEIR OWN published app (no new version, no review of the APK).
-- Only presentation fields can change; version, approval, flags, ratings and the APK link are untouched.
-- (A new APK link goes through the normal submission + security scan instead.)
create or replace function public.update_my_app(
  p_app_id text,
  p_name text,
  p_description text,
  p_category text,
  p_logo text,
  p_screenshots text[],
  p_video_url text default '',
  p_has_ads boolean default false,
  p_size text default null,
  p_expected_release text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  a public.apps%rowtype;
  shots text[];
begin
  select * into a from public.apps where id = p_app_id for update;
  if not found then raise exception 'app not found'; end if;
  if not (a.owner_uid = public.uid() or public.is_admin()) then raise exception 'not your app'; end if;
  if coalesce(a.is_suspended, false) and not public.is_admin() then
    raise exception 'this app is suspended and cannot be edited';
  end if;

  p_name := btrim(coalesce(p_name, ''));
  p_description := btrim(coalesce(p_description, ''));
  if char_length(p_name) < 2 or char_length(p_name) > 80 then raise exception 'name must be 2-80 characters'; end if;
  if char_length(p_description) < 20 or char_length(p_description) > 8000 then
    raise exception 'description must be 20-8000 characters';
  end if;
  if btrim(coalesce(p_logo, '')) = '' then raise exception 'an app icon is required'; end if;
  if char_length(coalesce(p_category, '')) > 40 then raise exception 'category too long'; end if;

  select coalesce(array_agg(btrim(x)) filter (where btrim(x) <> ''), '{}') into shots from unnest(coalesce(p_screenshots, '{}')) x;
  if cardinality(shots) > 12 then raise exception 'too many screenshots (max 12)'; end if;
  if cardinality(shots) < 1 and not coalesce(a.is_upcoming, false) then raise exception 'add at least one screenshot'; end if;

  p_video_url := btrim(coalesce(p_video_url, ''));
  if p_video_url <> '' and (p_video_url !~* '^https?://' or char_length(p_video_url) > 500) then
    raise exception 'video link must be a web address';
  end if;

  update public.apps set
    name = p_name,
    description = p_description,
    category = coalesce(nullif(btrim(p_category), ''), category),
    logo = btrim(p_logo),
    screenshots = shots,
    video_url = p_video_url,
    has_ads = coalesce(p_has_ads, false),
    size = coalesce(nullif(left(btrim(coalesce(p_size, '')), 20), ''), size),
    expected_release = case when coalesce(is_upcoming, false) then left(coalesce(p_expected_release, expected_release, ''), 80) else expected_release end,
    updated_at = now()
  where id = p_app_id;
end $$;

revoke all on function public.update_my_app(text, text, text, text, text, text[], text, boolean, text, text) from public, anon;
grant execute on function public.update_my_app(text, text, text, text, text, text[], text, boolean, text, text) to authenticated;
