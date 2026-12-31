# Ölçümler (31 Aralık 2026)

Hepsi iç içe Hyprland'de, 1920x1080, 60 Hz sahte ekranda, aynı makinede. Gerçek panelde ve gerçek
trackpad'le ölçülmedi. Bütün süre ve yaylar `orchard/motion.json` içinde ve TAHMİNDİR: karşılaştıracak
Mac kaydı yok. Eski kabuk aynı düzenekle ölçülmedi, "şu kadar hızlandı" denemez.

| Ne | Ortalama | En kötü | 25 ms'den geç kare |
|---|---|---|---|
| Genie: küçült, geri al, ortada dönüş | 16,67 ms | 16,8 ms | 0 |
| Spaces: geçiş, ortada dönüş, parmak bırakma, yakalama (taklit kaydırma) | 16,7 ms | 17,8 ms | 0 |
| Pencere taşıma, tam ekran, ortada dönüş | 16,7 ms | 16,8 ms | 0 |
| Dock | – | 19–23 ms | 0 |
| Mission Control | – | 27 ms | 1 (başlangıçta) |
| Uygulama ızgarası | – | 39 ms | 1 (ilk kare) |
| Bildirimler | – | 18 ms | 0 |

- Ortada dönüş, eklentisiz Hyprland'e göre hızdaki en büyük sıçrama: Spaces 29 → 2 ekran/sn, taşıma 3205 → 1467 px/sn
  (yayın kendi gücü zaten bu kadarını değiştirir).
- Zorlama testi 12/12 (hyprglass, hyprbars, orchard-snap birlikte): `tests/genie_stress.py`
- Filmler ekrana giden tampondan okunur: `tests/film.py`, `tests/surfaces.py`

Denenmedi: gerçek trackpad, ikinci monitör, ızgarada iki parmakla sayfa, ekran görüntüsü küçük resmini
atma, masaüstü simgesi sürükleme, duvar kâğıdı geçişi, eklentinin günlük uzun kullanımı.
