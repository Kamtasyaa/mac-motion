# Görev: Hyprland için sıfırdan bir macOS animasyon motoru ("mac-motion")

Benimle Türkçe ve kısa konuş. Kodu satır satır anlatma. Bana denetmek istediğin şeyi tek komutla çalıştırılır halde ver.

## Amaç
Masaüstüm Hyprland + orchard ile macOS'a benziyor. Şu an her animasyon kendi süresi ve eğrisiyle ayrı ayrı yazılmış. Bunun yerine tek bir motor istiyorum: yay fiziğiyle çalışan, yarıda kesilebilen, hızını koruyan ve gerçek Mac'e olabildiğince yakın.

"Bitti" demenin ölçüsü:
- Animasyon sürerken yön değiştirince (küçülürken geri açmak gibi) sıçrama yok, o anki konum ve hızdan devam ediyor.
- Başında ve sonunda tek kare bile boşluk, çift görüntü ya da titreme yok.
- Ekranın yenileme hızında kare kaçırmıyor. Bunu gözle değil, ölçerek göster.
- Bütün süreler ve yay değerleri tek dosyada.

## Mevcut durum (başlamadan kendin doğrula)
- CachyOS. Asıl masaüstüm GNOME, Hyprland yanında kurulu. Hyprland 0.57 civarı, ayarları Lua ile (`hl.*`).
- orchard: `~/.local/opt/orchard`, sabit commit `3bdb1681519c93dfa3349d7bf21dd8809bbef4c7`, kaynak github.com/Tjabooo/orchard (MIT). Quickshell/QML kabuğu + Hyprland Lua ayarı + `plugins/orchard-snap` (C++ Hyprland eklentisi).
- Kabuk servisi: `orchard-shell.service` (kullanıcı servisi). Makineye özel ayar: `~/.config/orchard/host.lua`. `hyprbars` ve `hyprglass` eklentileri de yüklü olabilir.
- `mac-cila.sh` diye bir yama yazılmıştı, uygulamış da olabilirim uygulamamış da: `git -C ~/.local/opt/orchard status` ve `~/.config/orchard/cila.lua` ile bak. İçinde yeni bir genie shader'ı (`shell/shaders/genie.vert`), QML zamanlama değişiklikleri, font düzeltmesi ve Hyprland animasyon ayarları var. Script `~/İndirilenler` içinde olmalı.
- Ekran ölçeği %125, klavye `tr,us`. Ekran kartını, yenileme hızını ve sürümleri kendin tespit et.

## Mimari (önerim; daha iyisini bulursan önce gerekçesiyle söyle)
İki katman, tek ayar dosyası:

1. **Kabuk tarafı (QML):** `Motion` adında tek bir singleton ve yeniden kullanılabilir bir yay bileşeni.
   - Durum: konum + hız + hedef. Hedef değişince konum ve hız korunur.
   - Kare süresine göre ilerlesin, sabit adımla değil. Kritik sönümlü ve az sönümlü yayı kapalı formülle çöz, Euler ile değil.
   - Yayları `response` ve `dampingFraction` ile tanımla: `stiffness = (2π/response)²`, `damping = 4π·dampingFraction/response` (kütle 1).
   - Durunca kare istemeyi bıraksın, boşta CPU/GPU yemesin.
   - orchard'daki bütün `NumberAnimation` / `Behavior` kullanımlarını tek tek buna taşı.
2. **Pencere tarafı (C++ Hyprland eklentisi):** Dock'a küçülme ve geri açma, pencere açılma/kapanma, tam ekran, Spaces geçişi.
   - Şu anki genie, pencerenin donmuş bir resmini Quickshell katmanında oynatıyor. Bu yüzden gölge ve hyprbars başlığı animasyona katılmıyor, içerik donuyor, başta yakalama gecikmesi oluyor. Eklenti canlı pencere dokusunu gölgesi ve başlığıyla birlikte bükmeli.
   - Dock hedefini kabuk bildirsin. Dock kayarken hedef canlı güncellensin.
   - Örnek olarak `plugins/orchard-snap` ve github.com/shlok-shinde/nothing-liquid (genie küçültmesi var) kodlarına bak. Kod almadan önce lisansını kontrol et.

Eklentiye geçmeden önce basit bir denemeyle canlı pencere dokusunun gerçekten bükülebildiğini kanıtla. Olmuyorsa dur, seçenekleri söyle.

## Genie için işe yarayan matematik
- Huni sabit: genişlik, pencere üstünden Dock'a doğru smoothstep ile daralıyor.
- Aşama 1 (0 → 0.45): huni oluşur, alt kenar Dock'a iner. Aşama 2 (0.10 → 1): üst kenar huniden aşağı akar, `t²(2−t)`.
- Satır yüksekliği ∝ genişlik^g. `g`, en üst satırın en-boy oranı bozulmayacak şekilde her karede bulunur. Yoksa başlık çubuğu uzuyor.
- Bitiş, Dock'taki küçük resimle aynı yer ve boyut: ikon karesinin %92'sine sığdırılmış.
- Devir teslim: önce Dock karesi görünür, uçan resim 2 kare sonra kalkar. Geri açarken tersi.
- Bunlar başlangıç noktası. Motorda aşamalar da kesilebilir olmalı.

## Kapsam ve sıra
Her aşama sonunda dur, bana denet, onay alınca devam et.
1. İnceleme: bütün animasyonların listesi (dosya, şu anki süre/eğri, sorun) ve kısa plan. Kod yazma.
2. QML motoru + testleri + Dock (büyüteç, zıplama, yer açma, gizlenme).
3. Menüler, Spotlight, bildirimler, Control Centre, uygulama ızgarası, Mission Control.
4. Eklenti: genie küçültme/geri açma.
5. Eklenti: açılma, kapanma, tam ekran, Spaces ve trackpad'le parmağı takip eden geçişler.
6. Son ayar, performans ölçümü, kurulum ve kaldırma script'i.

## Gerçek Mac'e benzetme
Elimde Mac yok. "Tıpatıp aynı" deme, ölçmeden iddia etme. 2. aşamadan önce benden referans ekran kaydı iste (Mac'te Shift basılıyken küçültme yavaş çekim oynar). Kayıt verirsem kare kare ölçüp değerleri ona göre ayarla. Vermezsem hangi değerlerin tahmin olduğunu yaz.

## Kurallar
- `~/.local/opt/orchard` içinde geliştirme yapma: `mac-cila.sh` oradaki commit edilmemiş değişiklikleri siler. `~/Projeler/mac-motion` içinde kendi git deposunda çalış, orchard'ı oraya klonla, hazır olunca script'le kur.
- Eklentiyi ilk kez asla açık oturumuma yükleme, çökerse bütün oturumum kapanır. Önce iç içe Hyprland'de (Hyprland penceresi içinde ikinci Hyprland, ayrı config) dene. Asıl oturuma yüklemeden önce bana sor ve işlerimi kaydetmemi söyle.
- Yüklü bir `.so` dosyasının üstüne yazma, Hyprland çöker. Yeni ada yazıp yeniden adlandır.
- Hyprland eklenti API'sini ezberden yazma. Kurulu başlıkları (`/usr/include/hyprland`) ve kurulu sürümün belgelerini oku.
- Hyprland güncellenince eklenti uyumsuz kalabilir. O durumda oturum bozulmasın, sessizce eklentisiz animasyona dönsün.
- GNOME'a dokunma: gsettings, `gtk-3.0`, `gtk-4.0` ve `~/.config/autostart/mac-modu-gnome.desktop` olduğu gibi kalsın.
- `sudo`, paket kurma ve silme için önce sor. Commit'ler yerelde kalsın, hiçbir yere push etme.
- Her kurulum tek komutla geri alınabilsin.

## Doğrulama
- Yay çözücüye birim testi: hedefe varıyor, 60/120 Hz'de aynı sonucu veriyor, yarıda kesilince hız sürekli kalıyor.
- Görsel animasyonları kare kare çizdirip kendin bak. QML shader'ları için `qsb` (paket: `qt6-shadertools`) ve ekran dışı `QQuickView` işe yaradı.
- Performansı gerçek kare süreleriyle raporla: ortalama, en kötü, kaçan kare.
- Deneyemediğin şeyi "çalışıyor" diye yazma, "denenmedi" de.

Şimdi 1. aşamayla başla.
