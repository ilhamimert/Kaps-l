-- Erişim kuralı düzeltmesi. Mevcut veritabanında Supabase SQL Editor'da bir kez çalıştırın
-- (tekrar çalıştırmak zararsızdır). Ardından mobil uygulamanın güncel sürümünü yayınlayın:
-- eski sürüm kapsül açma ekranında artık veri okuyamaz.
BEGIN;

-- Profiller yalnız giriş yapmış kullanıcılara görünür.
DROP POLICY IF EXISTS "Users are viewable by everyone" ON public.users;
DROP POLICY IF EXISTS "Users are viewable by signed-in users" ON public.users;
CREATE POLICY "Users are viewable by signed-in users" ON public.users
    FOR SELECT TO authenticated USING (true);

-- Kapsül tablosu doğrudan yalnız sahibine açık; başkalarının konumu okunamaz.
DROP POLICY IF EXISTS "Capsules are viewable by everyone" ON public.capsules;
DROP POLICY IF EXISTS "Users can view own capsules" ON public.capsules;
CREATE POLICY "Users can view own capsules" ON public.capsules
    FOR SELECT TO authenticated USING (auth.uid() = user_id);

-- Yakındaki kapsüller yalnız bu fonksiyonla (dar yarıçapta, konum döndürmeden) okunur.
ALTER FUNCTION public.get_nearby_capsules(double precision, double precision, integer)
    SECURITY DEFINER SET search_path = public, extensions;
REVOKE ALL ON FUNCTION public.get_nearby_capsules(double precision, double precision, integer)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_nearby_capsules(double precision, double precision, integer)
    TO authenticated, service_role;

-- Tek kapsülü açma: kimliği bilinen aktif kapsül, konum alanı olmadan.
CREATE OR REPLACE FUNCTION public.get_capsule(target_id uuid)
RETURNS TABLE (
    id uuid, user_id uuid, content_text text, song_name varchar, artist_name varchar,
    mood varchar, is_indoor boolean, unlock_count integer, created_at timestamptz
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT c.id, c.user_id, c.content_text, c.song_name, c.artist_name,
           c.mood, c.is_indoor, c.unlock_count, c.created_at
    FROM public.capsules c
    WHERE c.id = target_id AND c.is_active AND c.expires_at > now()
$$;
REVOKE ALL ON FUNCTION public.get_capsule(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_capsule(uuid) TO authenticated, service_role;

-- Mesaj yalnız kendi etkin eşleşmesine yazılabilir.
DROP POLICY IF EXISTS "Users can send messages" ON public.messages;
CREATE POLICY "Users can send messages" ON public.messages
    FOR INSERT TO authenticated WITH CHECK (
        auth.uid() = sender_id
        AND EXISTS (
            SELECT 1 FROM public.matches m
            WHERE m.id = match_id AND m.status = 'active'
              AND auth.uid() IN (m.user1_id, m.user2_id)
        )
    );

COMMIT;
