DROP POLICY IF EXISTS "Anyone can read app settings" ON public.app_settings;
DROP POLICY IF EXISTS "Anyone can read public app settings" ON public.app_settings;
CREATE POLICY "Anyone can read public app settings"
  ON public.app_settings FOR SELECT
  USING (key IN ('donate_url', 'current_season'));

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

CREATE POLICY "Team owners replace their team avatar"
  ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name))
  WITH CHECK (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name));

CREATE POLICY "Team owners delete their team avatar"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'team-avatars' AND public.can_manage_team_avatar(auth.uid(), name));