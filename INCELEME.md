# 1. aşama: inceleme ve plan

Tarih: 2026-12-31. Kod yazılmadı, sisteme dokunulmadı.
Sorunlar **kod okunarak** bulundu. Ekranda kare kare ölçülmedi, kare süresi de henüz ölçülmedi.

## Sistem

| | |
|---|---|
| Ekran | eDP-1, 1920x1080, **60,008 Hz** (tek mod, VRR kapalı), ölçek 1.25. Kare bütçesi 16,66 ms |
| Ekran kartı | Intel Iris Xe (Tiger Lake GT2), i915, Mesa 26.3.3 |
| Hyprland | 0.57.2 (`11cbc6c`), aquamarine 0.16.0, hyprutils 0.14.5 |
| Kabuk | Quickshell 0.3.2, Qt 6.12.1, qt6-shadertools kurulu (`/usr/lib/qt6/bin/qsb`, PATH'te değil) |
| orchard | `3bdb168` + **mac-cila uygulanmış** (12 dosya değişik, commit edilmemiş; `cila.lua` yüklü) |
| Yüklü eklentiler | orchard-snap 0.4, hyprbars 1.0, hyprglass 1.3.0 |
| Dock | 52 px, büyüteç açık (92 px), otomatik gizlenme kapalı, efekt genie |

Uyarı: Quickshell, Qt 6.12.0 ile derlenmiş ama sistemde 6.12.1 var. Kendi günlüğü "çökebilir, yeniden derlenmeli" diyor.

## Kabuk (QML): 39 animasyon nesnesi, 18 Behavior

`mac` = bezier 0.32, 0.72, 0, 1. Yollar `shell/` altında.

### Dock (2. aşama)
| Ne | Yer | Şu an | Sorun |
|---|---|---|---|
| Büyüteç giriş/çıkış | dock/Dock.qml:68 | 200 ms OutCubic | Çıkışta yumuşama fiilen yok: imleç ayrılınca `mx` -1000 oluyor, ölçek anında 1'e düşüyor |
| İmleci izleme | dock/DockTile.qml:44 | animasyonsuz | Boyut imlece doğrudan bağlı |
| Yer açma | dock/DockTile.qml:50 | 320 ms mac | Yalnız giriş var. Simge kalkınca satır anında kapanıyor |
| Genişlik | dock/DockTile.qml:54 | 260 ms mac | Büyüteç açıkken devre dışı |
| Kenara kayma | dock/DockTile.qml:56 | 200 ms OutCubic | Hedef değişince hız sıfırlanıyor |
| Açılış zıplaması | dock/DockTile.qml:111 | 300+300 ms Quad | Uygulama açılınca havadayken `lift = 0`, simge yere ışınlanıyor |
| Çöp sepeti | dock/DockTile.qml:82 | 110 + 260 ms | Kesilince hız kaybı |
| Basınca kararma | dock/DockTile.qml:96 | 140 ms doğrusal | Eğri yok |
| Rozet / etiket | dock/DockTile.qml:152, 174 | 180 / 140 ms OutQuad | Küçük |
| Gizlenme | dock/Dock.qml:375 | 380 ms mac | Yarıda dönünce hız sıfırlanıyor |
| Sürükleme bırakma | overlays/MinimizeFx.qml:200 + dock/Dock.qml:300 | 170 ms, ayrı 180 ms sayaç | Bitiş sayaçla tahmin ediliyor |
| Uçup gitme (poof) | overlays/MinimizeFx.qml:205 | 420 / 160 ms OutCubic | Yok |

### Genie (4. aşamada eklentiye geçecek)
| Ne | Yer | Şu an | Sorun |
|---|---|---|---|
| Uçuş | overlays/MinimizeFx.qml:104 | 500 ms doğrusal, eğri shader'da (scale: 300 ms InOutQuad) | Kesilemiyor |
| Başlama gecikmesi | services/Wm.qml:141, MinimizeFx.qml:103 | `hyprctl` süreci + ilk yakalama + 50 ms | Tuşa basınca gecikme |
| Devir teslim | MinimizeFx.qml:93-103 | 34, 40, 50, 150, 280, 450 ms sayaçlar | Kareye değil süreye bağlı; yük altında boşluk ya da çift görüntü olabilir |
| Aynı anda ikinci pencere | services/Shell.qml:56 | `minFx` doluysa iptal | İkinci küçültme ya da yarıda geri açma animasyonsuz |

### Diğerleri (3. aşama)
| Ne | Yer | Şu an | Sorun |
|---|---|---|---|
| Menü ve paneller | bar/PopupLayer.qml:90 | 60 / 140 ms OutCubic | Hyprland'in katman solması da çalışıyor: iki solma üst üste. QML tarafında kapanış yok |
| Bildirim girişi | bar/Banners.qml:46 | 480 ms mac | Liste JS dizisi: yeni bildirim gelince eskiler de baştan kayar, 5 sn sayaçları da sıfırlanır |
| Bildirim çıkışı | bar/Banners.qml | yok | Anında kayboluyor, alttakiler zıplıyor |
| Uygulama ızgarası | overlays/Launchpad.qml:55-56 | 380 / 200 ms | Kısayolla kapatınca çıkış animasyonu atlanıyor |
| Izgara sayfaları | overlays/Launchpad.qml:142 | 460 ms mac | Parmağı takip etmiyor, 380 ms bekleme var |
| Izgara simgesi | overlays/Launchpad.qml:175 | 90 ms doğrusal | Küçük |
| Mission Control | overlays/MissionControl.qml:39, 44 | 440 / 340 ms mac | Kısayolla kapatınca çıkış atlanıyor; parmağı takip etmiyor |
| Spotlight, uygulama değiştirici, iletişim kutuları, ekran görüntüsü çubuğu | overlays/*.qml | QML animasyonu yok | Yalnız Hyprland solması |
| Ses/parlaklık göstergesi | overlays/Osd.qml | QML animasyonu yok | Yalnız Hyprland solması |
| Ekran görüntüsü küçük resmi | overlays/ScreenshotThumb.qml:39 | 280 ms OutCubic | Çıkış yok; fırlatma hızı kullanılmıyor |
| Anahtar düğmesi | widgets/MacSwitch.qml:17, 25 | 150 / 170 ms | Küçük |
| Menü çubuğu vurgusu | bar/MenuBar.qml:197, BarButton.qml:35 | 90 ms doğrusal | Küçük |
| Masaüstü simgeleri | desktop/Desktop.qml:401-402 | 220 ms / 340 ms OutBack | Bırakma hızı kullanılmıyor |
| Çöpe uçuş | desktop/Desktop.qml:426 | 320 ms In* | Hedefe en hızlı anında varıp kesiliyor |
| Duvar kâğıdı geçişi | desktop/Desktop.qml:39, 48 | 700 ms InOutQuad | Yay gerekmez, süresi ortak dosyaya geçer |

## Pencere tarafı (Hyprland, `cila.lua`)

| Ne | Şu an | response / damping | Aşama |
|---|---|---|---|
| Açılma | yay 380 / 37, popin %90 | 0,322 / 0,95 | 5 |
| Taşıma | yay 210 / 29 | 0,434 / 1,00 | 5 |
| Spaces | yay 160 / 25, slide | 0,497 / 0,99 | 5 |
| Kapanma | bezier, hız 1.6, popin %94 | – | 5 |
| Solmalar | bezier, hız 1.2 – 2 | – | 5 |
| Katmanlar | bezier, hız 0.8 / 1.6 | – | 3 |

- **Hyprland'in kendi yayı konumda hızı korumuyor.** `hyprutils/animation/AnimatedVariable.hpp:232`: hız yalnız tek sayılı değerlerde yeni mesafeye göre düzeltiliyor. Konum ve boyut `Vector2D` olduğu için düzeltme atlanıyor; yarıda yön değişince hız sıçrar. Yani "hızı koru" şartı yalnız ayarla sağlanamaz, eklenti gerekir.
- **Spaces için trackpad kaydırması orchard'da bilerek kapalı** (`hypr/orchard.lua:620`). Hyprland'in hazır hareketi var, 5. aşamada açılacak.

## Canlı pencereyi bükmek mümkün mü?

Büyük ihtimalle evet, **henüz denenmedi**. 4. aşamanın ilk işi bu deneme.

- Hyprland 0.57'de bunun arayüzü var: `IWindowTransformer` (`render/transformer/Transformer.hpp`). Pencereyi ayrı bir yüzeye çizip eklentiye veriyor. Genie için fonksiyon kancası gerekmeyebilir.
- nothing-liquid'in genie'si bu yöntemle çalışıyor. Kodu `hyprglass` alt modülünde (`src/Genie.cpp`), lisansı **BSD-3**: atıfla kullanılabilir. Ana depo GPLv3, oradan kod alınmayacak.
- O genie de istediğimizi tam vermiyor: süreye bağlı, yarıda geri açınca baştan başlıyor, hedefi sabit.

Denemenin cevaplaması gerekenler:
1. hyprbars başlığı ve gölge bu yüzeye giriyor mu?
2. hyprglass açıkken cam bozuluyor mu? Ayrı yüzeyde arkadaki masaüstü yok, cam onu örnekliyor.
3. Açılır menüler (popup) dönüşüme girmiyor; animasyon sırasında ne oluyor?

## Plan

**Önerinden iki fark**
1. Eklenti fonksiyon kancası yerine `IWindowTransformer` kullanır: resmî arayüz, güncellemede kırılma ihtimali daha düşük.
2. Ortak ayar dosyası `motion.json` olur. QML ve C++ doğrudan okur; Lua'yı QML okuyamaz.

**Ortak:** Yay çözücü iki dilde yazılır (JS ve C++), ikisi de aynı test verisiyle sınanır.

**2. aşama**
1. Git deposu, orchard kopyası (`3bdb168` + mac-cila yaması ayrı commit).
2. `Motion` singleton, `Spring` bileşeni, `motion.json`. Durunca kare istemez.
3. Birim testleri: hedefe varış, 60/120 Hz eşitliği, kesintide hız sürekliliği.
4. Dock: büyüteç, zıplama, yer açma **ve kapama**, kayma, gizlenme.
5. Kare süresi ölçümü: önce şimdiki hâl, sonra yenisi.
6. Tek komutla kurulum ve geri alma.

**3. aşama:** Tablodaki diğerleri. Çift solma kaldırılır, bildirim listesi yerinde güncellenen modele geçer, kısayolla kapatma da animasyonlu olur.

**4. aşama:** İç içe Hyprland'de bükme denemesi → sonuç sana → genie. Eklenti yüklenemezse şimdiki QML genie'si yedek kalır.

**5. aşama:** Açılma, kapanma, tam ekran, Spaces, parmağı takip eden geçişler.

**6. aşama:** Son ayar, ölçüm raporu, kurulum/kaldırma script'i.

## Mac kaydı gelmezse
Bütün yay değerleri **tahmin** olur ve `motion.json` içinde öyle işaretlenir.
