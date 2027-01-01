# mac-motion

Hyprland için mac tarzı, yaylı ve yarıda kesilebilen animasyonlar.
[Tjabooo/orchard](https://github.com/Tjabooo/orchard) masaüstünün üstüne kurulur.

*Interruptible, spring-driven macOS-style motion for Hyprland, built on top of
[orchard](https://github.com/Tjabooo/orchard): a live genie effect, Spaces that keep your finger's
speed, a pointer that grows when you shake it. The docs are in Turkish; the code comments are mostly in English.*

![Genie: pencere Dock'a akıyor, yarı yolda geri dönüyor](docs/genie.webp)

## Neler var

- **Genie.** Pencere Dock'a canlı akar. Yarı yolda fikrini değiştirirsen zıplamadan, hızını koruyarak geri döner.
- **Spaces, pencere taşıma, tam ekran.** Hareket ortasında yön değiştirince hız kaybolmaz. Parmağı bırakınca kaldığı hızla devam eder.
- **Mission Control parmağın ucunda.** Üç parmakla yukarı ittikçe açılır, durunca durur, bırakınca parmağın hızıyla devam eder. Aşağı itince App Exposé.
- **Masaüstünde Hızlı Bakış.** Simgeyi seçip boşluğa basınca dosya simgesinden büyüyerek açılır: resim, PDF, film, metin. Oklarla sıradakine geçilir.
- **Erişilebilirlik.** Ayarlar → Appearance: kontrastı artır, hareketi azalt, saydamlığı azalt.
- **Dock.** Büyüteç, yer açma, zıplama, gizlenme ve bırakma yaylarla çalışır.
- **Menüler, bildirimler, Spotlight, Mission Control, uygulama ızgarası.** Açılışları da kapanışları da yaylı.
- **Liquid Glass.** Dock ve paneller arkalarındakini büker ve renklendirir (hyprglass eklentisiyle).
- **Sallayınca büyüyen imleç.**
- **Açık / koyu.** Kenarlık, başlık çubuğu, cam ve uygulamalar birlikte döner.

| | |
|---|---|
| ![Koyu](docs/desktop-dark.jpg) | ![Açık](docs/desktop-light.jpg) |
| ![Denetim Merkezi](docs/control-centre.jpg) | ![Mission Control](docs/mission-control.jpg) |

![İmleç sallayınca büyüyor](docs/pointer.webp)

## Kurulum

Gerekenler: Lua config'li Hyprland (0.57.2 ile denendi), `make`, bir C++ derleyicisi ve Hyprland başlık dosyaları.
Şimdilik yalnızca tek bir makinede (CachyOS, Intel Iris Xe) denendi. Aşağıdaki sıfırdan kurulum başka bir makinede sınanmadı.

1. Önce orchard. Kurulum betiği onu `~/.local/opt/orchard` içinde arar:

   ```sh
   git clone https://github.com/Tjabooo/orchard ~/.local/opt/orchard
   cd ~/.local/opt/orchard
   ./install.sh --check     # eksik komutları listeler
   ./install.sh
   rice hook install
   ```

   Monitör ve klavye ayarları için [orchard'ın kendi README'sine](https://github.com/Tjabooo/orchard#install) bak.

2. Sonra mac-motion. Masaüstü kodu bu reponun `orchard` dalında durur ve `orchard/` klasörüne gelir:

   ```sh
   git clone https://github.com/Kamtasyaa/mac-motion
   cd mac-motion
   git clone -b orchard https://github.com/Kamtasyaa/mac-motion orchard
   ./install.sh
   ```

3. İsteğe bağlı eklentiler: `orchard build-plugins` (başlık çubukları ve kenara yapıştırma), `orchard glass on` (Liquid Glass).

Oturumu kapatıp açınca başlar. Kurulum `~/.local/opt/orchard` klasörüne dokunmaz, değiştirdiği iki dosyayı yedekler.

| Komut | Ne yapar |
|---|---|
| `./install.sh` | kurar ya da günceller |
| `./install.sh durum` | ne kurulu, eklenti açık mı |
| `./install.sh ac` | çökmeden sonra kapanan eklentiye yeniden izin verir |
| `bash ~/.local/opt/mac-motion/mac-motion.sh kaldir` | önceki haline döndürür |

**Hyprland her güncellendiğinde `./install.sh` yeniden çalıştırılmalı:** eklenti, derlendiği Hyprland sürümüne bağlıdır.

## Ayar

Bütün süreler ve yaylar tek dosyada: `orchard/motion.json`. `response` saniye cinsinden süre, `damping` sönüm (1 = taşma yok).
İmlecin büyümesini kapatmak için `cursor.shake.size` değerini 1 yap. Değişiklikten sonra `./install.sh`.

Değerler göz kararı; gerçek bir Mac kaydıyla karşılaştırılmadı.

## Testler

Testler gerçek oturuma dokunmaz: kendi ev klasörü olan, iç içe ikinci bir Hyprland'de çalışır.

```sh
tests/rehearse.sh                # prova oturumunu kurar ve açar
python3 tests/genie_stress.py    # uçarken kapatma, reload, eklentiyi sökme
tests/appearance.sh              # açık/koyu geçişi
python3 tests/keys.py            # fare olmadan: Mission Control, menüler, Dock, ayarlar, geri alma, bildirimler
python3 tests/tour.py            # her paneli ve ayar bölmesini açar, resmini çeker (appearance=light gibi ayarlarla da)
python3 tests/glass_text.py      # camdaki yazı, arkasında zıt renkli pencere varken okunuyor mu
python3 tests/contrast.py        # temanın renkleri 4,5:1 (prova oturumu gerekmez)
python3 tests/backend.py         # bin/orchard komutları, her şeyin yerine taklidi konarak (prova oturumu gerekmez)
tests/nested/run.sh stop         # kapatır
```

`tests/readme.py` bu sayfadaki resimleri çeker. Kare süreleri [OLCUM.md](OLCUM.md) içinde.

## Teşekkür

Masaüstünün kendisi [Tjabooo/orchard](https://github.com/Tjabooo/orchard) (MIT, lisansı `orchard` dalında).
Başlık çubukları [hyprbars](https://github.com/hyprwm/hyprland-plugins), cam [hyprglass](https://github.com/hyprnux/hyprglass).
Apple ile bir ilgisi yoktur.
