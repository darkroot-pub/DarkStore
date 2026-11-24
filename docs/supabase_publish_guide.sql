-- Optional. Run once in the Supabase SQL editor.
-- The "Publish guide" admin page saves to app_config key 'publishGuideConfig'.
-- Admins can already save it. This line lets STAFF with the "content" permission save it too
-- (without it the key falls under the stricter "settings" area).
create or replace function public.config_area(p_key text)
 returns text
 language sql
 immutable
as $function$
  select case
    when p_key in ('navUiConfig','profileUiConfig','premiumUiConfig','homeLayout','appBoxUiConfig','recommendConfig') then 'design'
    when p_key in ('announceConfig','eventConfig','faqConfig','shareConfig','searchConfig','publishGuideConfig') then 'content'
    when p_key in ('supportConfig','chatRules') then 'support'
    when p_key in ('adsConfig','unityAdsConfig') then 'ads'
    when p_key = 'reviewConfig' then 'reviews'
    when p_key = 'apiConfig' then 'api'
    else 'settings' end
$function$;
