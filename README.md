# CrossRoads — konuma dayalı kapsül eşleşme uygulaması

Bulunduğun yere bir "kapsül" (metin, şarkı, ruh hali) bırakırsın. O noktanın yakınından geçen
biri kapsülü açıp cevap yazabilir; kapsül sahibi de karşılık verirse eşleşme oluşur ve
sohbet açılır.

## Yapı

| Klasör | İçerik |
|---|---|
| `mobile/` | Flutter uygulaması (harita: `flutter_map`, durum: Riverpod, yönlendirme: `go_router`) |
| `backend/` | FastAPI servisi: kapsüller, kullanıcılar, eşleşmeler ve mesajlar |
| `supabase/` | Veritabanı şeması: PostGIS ile yakınlık sorgusu, eşleşme tetikleyicisi, RLS kuralları |

Yakınlık yarıçapı açık alanda 5 m, kapalı alanda 30 m'dir.

## Kurulum

Adımlar [KURULUM.md](KURULUM.md) dosyasında (Supabase, Railway, Flutter). Gerekli ortam
değişkenlerinin örneği `backend/.env.example` içindedir.

## Teknolojiler

Dart / Flutter · Python / FastAPI · Supabase (PostgreSQL, PostGIS)
