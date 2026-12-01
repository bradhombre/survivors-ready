-- Lovable security scan, Dec 2026. Two fixes, both safe to run more than once.

-- 1) app_settings: visitors only ever need donate_url (Donate button) and current_season
--    (new leagues, league pages). Everything else stays site-owner only, so a setting added
--    later can't become public by accident. The existing "Super admins can manage app
--    settings" policy (FOR ALL) still lets the site owner read every key.
DROP POLICY IF EXISTS "Anyone can read app settings" ON public.app_settings;
DROP POLICY IF EXISTS "Anyone can read public app settings" ON public.app_settings;
CREATE POLICY "Anyone can read public app settings"
  ON public.app_settings FOR SELECT
  USING (key IN ('donate_url', 'current_season'));

-- 2) team-avatars: a photo's path is <league id>/<team id>.<ext> (TeamAvatarUpload.tsx).
--    Before, any signed-in user could add, replace or delete any team's photo. Now only that
--    team's owner, the league's commissioner, or the site owner can. Viewing stays public.
CREATE OR REPLACE FUNCTION public.can_manage_team_avatar(_user_id uuid, _object_name text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT _user_id IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.league_teams lt
    WHERE lt.id::text = split_part(storage.filename(_object_name), '.', 1)
      AND lt.league_id::text = (storage.foldername(_object_name))[1]
      AND (lt.user_id = _user_id OR public.is_league_commissioner(_user_id, lt.league_id))
  )
$$;
REVOKE ALL ON FUNCTION public.can_manage_team_avatar(uuid, text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.can_manage_team_avatar(uuid, text) TO authenticated;

DROP POLICY IF EXISTS "Users can upload team avatars" ON storage.objects;
DROP POLICY IF EXISTS "Users can update team avatars" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete team avatars" ON storage.objects;
DROP POLICY IF EXISTS "Team owners upload their team avatar" ON storage.objects;
DROP POLICY IF EXISTS "Team owners replace their team avatar" ON storage.objects;
DROP POLICY IF EXISTS "Team owners delete their team avatar" ON storage.objects;

CREATE POLICY "Team owners upload their team avatar"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name));

-- Uploads use upsert, so replacing a photo needs UPDATE as well as INSERT
CREATE POLICY "Team owners replace their team avatar"
  ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name))
  WITH CHECK (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name));

CREATE POLICY "Team owners delete their team avatar"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name));
