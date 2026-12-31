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
| Genie açılışı (yeni: 734 ms, kapanış 501 ms) | 16,7 ms | 16,9 ms | 0 |
| Mission Control, 4 pencere, hareket sırasında | 16,7 ms | 18 ms (ayrıca bir kez 23 ms, hareket başlarken) | 0 |
| Uygulama ızgarasında iki parmakla sayfa (taklit) | 16,5 ms | 18 ms | 0 |
| Masaüstü simgesi sürükleme (taklit) | – | 24–29 ms | 0–2 |
| Ekran görüntüsü küçük resmini fırlatma (taklit) | – | 26 ms | 1 |
| Bildirimler | – | 18 ms | 0 |

- Ortada dönüş, eklentisiz Hyprland'e göre hızdaki en büyük sıçrama: Spaces 29 → 2 ekran/sn, taşıma 3205 → 1467 px/sn
  (yayın kendi gücü zaten bu kadarını değiştirir).
- Komuttan ilk kareye: uygulama ızgarası 240 → ~70 ms (girişten sonraki ilk açılışta simgeler 1,65 sn geç geliyordu, artık ilk karede), Mission Control ~105 ms (4 pencere): `tests/open_cost.py`
- Zorlama testi 12/12 (hyprglass, hyprbars, orchard-snap birlikte): `tests/genie_stress.py`
- Filmler ekrana giden tampondan okunur: `tests/film.py`, `tests/surfaces.py`

Denenmedi: gerçek trackpad, ikinci monitör, duvar kâğıdı geçişinin kare süresi, eklentinin günlük uzun kullanımı.
