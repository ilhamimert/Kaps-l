-- Eşleşme düzeltmesi. 001'den sonra Supabase SQL Editor'da bir kez çalıştırın
-- (tekrar çalıştırmak zararsızdır).
--
-- Akış: biri kapsülü açıp cevap yazar, kapsül sahibi cevabı görüp karşılık verirse
-- eşleşme oluşur ve sohbet açılır.
BEGIN;

-- Eski tetikleyici yalnız sahip kendi kapsülüne cevap yazarsa eşleştiriyor,
-- sahibin satırında ise kişiyi kendisiyle eşleştiriyordu.
DROP TRIGGER IF EXISTS on_capsule_reply ON public.capsule_unlocks;
DROP FUNCTION IF EXISTS public.check_and_create_match();

-- Açan kişi kapsülün sahibi olmadığı için sayaç RLS yüzünden hiç artmıyordu.
ALTER FUNCTION public.increment_unlock_count() SECURITY DEFINER SET search_path = public;
ALTER FUNCTION public.handle_new_user() SET search_path = public;

-- Açan kişi yalnız kendi cevabının metnini değiştirebilir (güncelleme kuralı yoktu,
-- bu yüzden cevaplar kaydedilmiyordu).
REVOKE UPDATE ON public.capsule_unlocks FROM anon, authenticated;
GRANT UPDATE (reply_text) ON public.capsule_unlocks TO authenticated;
DROP POLICY IF EXISTS "Users can update own reply" ON public.capsule_unlocks;
CREATE POLICY "Users can update own reply" ON public.capsule_unlocks
    FOR UPDATE TO authenticated
    USING (auth.uid() = opener_id) WITH CHECK (auth.uid() = opener_id);

-- Alıcı yalnız "okundu" işaretini değiştirebilir.
REVOKE UPDATE ON public.messages FROM anon, authenticated;
GRANT UPDATE (is_read) ON public.messages TO authenticated;
DROP POLICY IF EXISTS "Users can mark messages read" ON public.messages;
CREATE POLICY "Users can mark messages read" ON public.messages
    FOR UPDATE TO authenticated
    USING (
        sender_id <> auth.uid()
        AND EXISTS (
            SELECT 1 FROM public.matches m
            WHERE m.id = match_id AND auth.uid() IN (m.user1_id, m.user2_id)
        )
    );

-- Sahibin kendi kapsüllerine gelen cevaplar.
CREATE OR REPLACE FUNCTION public.get_capsule_replies()
RETURNS TABLE (
    unlock_id uuid, capsule_id uuid, reply_text text, replied_at timestamptz,
    username varchar, display_name varchar, match_id uuid
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT u.id, u.capsule_id, u.reply_text, u.unlocked_at,
           p.username, p.display_name, m.id
    FROM public.capsules c
    JOIN public.capsule_unlocks u ON u.capsule_id = c.id AND u.opener_id <> c.user_id
    JOIN public.users p ON p.id = u.opener_id
    LEFT JOIN public.matches m
        ON m.user1_id = LEAST(c.user_id, u.opener_id)
       AND m.user2_id = GREATEST(c.user_id, u.opener_id)
    WHERE c.user_id = auth.uid()
      AND u.reply_text IS NOT NULL
      AND (m.id IS NULL OR m.status = 'active')
    ORDER BY u.unlocked_at DESC
$$;
REVOKE ALL ON FUNCTION public.get_capsule_replies() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_capsule_replies() TO authenticated;

-- Sahip bir cevaba karşılık verir: eşleşme oluşur, kimliği döner.
CREATE OR REPLACE FUNCTION public.accept_reply(target_unlock uuid)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    other_id uuid;
    source_capsule uuid;
    result_id uuid;
BEGIN
    SELECT u.opener_id, u.capsule_id INTO other_id, source_capsule
    FROM public.capsule_unlocks u
    JOIN public.capsules c ON c.id = u.capsule_id
    WHERE u.id = target_unlock
      AND c.user_id = auth.uid()
      AND u.opener_id <> c.user_id
      AND u.reply_text IS NOT NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cevap bulunamadı' USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.matches (user1_id, user2_id, capsule_id)
    VALUES (LEAST(auth.uid(), other_id), GREATEST(auth.uid(), other_id), source_capsule)
    ON CONFLICT (user1_id, user2_id) DO NOTHING;

    -- Engellenmiş ya da bitmiş eşleşme yeniden açılmaz.
    SELECT m.id INTO result_id FROM public.matches m
    WHERE m.user1_id = LEAST(auth.uid(), other_id)
      AND m.user2_id = GREATEST(auth.uid(), other_id)
      AND m.status = 'active';

    IF result_id IS NULL THEN
        RAISE EXCEPTION 'Bu eşleşme kapalı' USING ERRCODE = '42501';
    END IF;
    RETURN result_id;
END;
$$;
REVOKE ALL ON FUNCTION public.accept_reply(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_reply(uuid) TO authenticated;

-- Sohbet ekranı yeni mesajları canlı dinliyor.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
       AND NOT EXISTS (
           SELECT 1 FROM pg_publication_tables
           WHERE pubname = 'supabase_realtime'
             AND schemaname = 'public' AND tablename = 'messages'
       )
    THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
    END IF;
END $$;

COMMIT;
