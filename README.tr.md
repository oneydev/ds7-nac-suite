<div align="center">

![DS 7 Crossback NAC Paketi](docs/tr/kapak.jpg)

[English](README.md) · **Türkçe**

**Continental NAC Wave 4** ekranlı **DS 7 Crossback (2018+)** için modlar. Windows ya da Mac'ten kurulur.

[![İndir v2.1](https://img.shields.io/badge/%C4%B0ndir-v2.1%20T%C3%BCrk%C3%A7e%20%28Windows%20%2B%20Mac%29-9E7636?style=for-the-badge)](https://github.com/oneydev/ds7-nac-suite/releases/download/v2.1/DS7-NAC-Suite-v2.1-TR.zip)
[![Önce oku](https://img.shields.io/badge/%C3%96nce%20oku-161B26?style=for-the-badge)](docs/tr/ONCE-OKU.md)
[![Rehber](https://img.shields.io/badge/Rehber-161B26?style=for-the-badge)](docs/tr/REHBER.md)

[![Yazılım](https://img.shields.io/badge/Yaz%C4%B1l%C4%B1m-44.07.33.32-15803D?style=flat-square)](#uyumluluk)
[![Sihirbaz](https://img.shields.io/badge/Sihirbaz-Windows%20%7C%20Mac-2563EB?style=flat-square)](#kurulum)
[![Lisans](https://img.shields.io/badge/Lisans-MIT-6B7280?style=flat-square)](LICENSE)

Türkiye'de 🇹🇷 **ONEY** tarafından geliştirildi

</div>

---

## Kurulum

Gerekenler: yazılımı **`44.07.33.32`** olan bir DS 7 Crossback, Windows bilgisayar ya da Mac ve bir **ESP32-S3** kartı (16 MB).

1. **[DS7-NAC-Suite-v2.1-TR.zip dosyasını indirin](https://github.com/oneydev/ds7-nac-suite/releases/download/v2.1/DS7-NAC-Suite-v2.1-TR.zip)** ve klasöre çıkarın. Aynı dosya Windows ve Mac'te çalışır.
2. Sihirbazı açın:
   - **Windows:** `DS7-Kurulum-Sihirbazi.exe` dosyasına çift tıklayın.
   - **Mac:** `mac_sihirbaz.command` dosyasına çift tıklayın. Mac engellerse **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç** deyin.
3. Dört adımı izleyin. Sihirbaz kurulumdan önce ve sonra Masaüstüne yedek alır; bitince araç ekranı kendiliğinden yeniden başlar.

İlk kez mi kuruyorsunuz? [Önce oku](docs/tr/ONCE-OKU.md) sayfasından başlayın. Eski sürümler [indirme sayfasında](https://github.com/oneydev/ds7-nac-suite/releases).

> [!IMPORTANT]
> v2.1'deki Android Auto görüntü düzeltmesi bir DS 7 Crossback'te doğrulandı (fotoğraflar aşağıda). Seçmeli Fabrika Dönüşü ve güncelleme USB'si adımı yalnız sahte bir NAC ve gerçek araç dosyalarının kopyalarıyla denendi, araçta henüz denenmedi. Ayrıntı: [sürüm notları](https://github.com/oneydev/ds7-nac-suite/releases/tag/v2.1).

## Araçta

| CarPlay harita | CarPlay müzik |
| :---: | :---: |
| ![CarPlay harita](docs/photos/carplay-12inch-fullscreen-map.jpg) | ![CarPlay müzik](docs/photos/carplay-12inch-fullscreen-music.jpg) |
| **Kadran: tam harita** | **Kadran: müzik ve harita** |
| ![Kadranda tam harita](docs/photos/cluster-fullscreen-map.jpg) | ![Kadranda müzik ve harita](docs/photos/cluster-diamond-media-nav.jpg) |
| **Android Auto harita** | **Android Auto müzik** |
| ![Android Auto harita](docs/photos/android-auto-fullscreen-map.jpg) | ![Android Auto müzik](docs/photos/android-auto-music.jpg) |
| **Android Auto ile kadran haritası** | **Android Auto ile kadran: müzik ve harita** |
| ![Android Auto kadran haritası](docs/photos/android-auto-cluster-map.jpg) | ![Android Auto ile kadranda müzik ve harita](docs/photos/android-auto-cluster-media-nav.jpg) |
| **Ses çubuğu** | |
| ![Ses çubuğu](docs/photos/volume-bar-real-car.jpg) | |

<sub>Android Auto fotoğrafları bir kullanıcının DS 7'sinde v2.1 ile çekildi.</sub>

## Özellikler

Her modül isteğe bağlıdır ve sonradan kaldırılabilir. İki parmakla yakınlaştırma için ilk iki modül gerekir.

| Modül | Ne yapar |
|---|---|
| **Tam ekran CarPlay ve Android Auto** | 12" ekranı `1760×720` ölçüsünde, DS 7'nin eğik çerçevesine göre doldurur |
| **Akıcı arayüz ve hızlı dokunma** | 49 Hz ekran, daha az dokunma gecikmesi, CarPlay'de haritayı sürükleme |
| **Kadranda harita ve yol tarifi** | Telefondaki harita dijital kadranda; dönüş oku, mesafe ve varış saatiyle |
| **Kadranda müzik** | Kadranın solunda şarkı, sanatçı ve albüm kapağı |
| **Ses çubuğu** | Şampanya çerçeveli, ince füme cam çubuk |
| **İki parmakla yakınlaştırma** | CarPlay haritalarında |
| **Telefon tuşu** | CarPlay ana ekranını açar |
| **Sistem rahatlatma** | Arka plandaki 5 kayıt servisini kapatır |
| **Android Auto otomatik başlatma** | Telefon USB ile bağlanınca Android Auto'yu açar |

Geri görüş kamerasına ve fabrika ses ayarına dokunulmaz. Uygun araçlarda kadran haritasını video çipi çözer; bu bölüm yalnız park hâlindeki bir araçta denendi.

Solda müzik, sağda harita için aracın **Kişisel** kadran görünümü kullanılır; nasıl açıldığı [rehberde](docs/tr/REHBER.md#6-sık-sorulanlar) yazıyor.

## Uyumluluk

Araç ekranında **Ayarlar → Sistem Ayarları → Sistem Konfigürasyonu → İncele** yolunu açın.

| Yazılım | Ne yapmalı |
|---|---|
| **`44.07.33.32`** | Doğrudan kurun |
| **`44.06`, `42.x` ya da başka bir sürüm** | Önce güncelleyin. 1. adımdaki **Güncelleme USB'si Hazırla**, yazılımı ve lisansı FAT32 USB belleğe indirir. [Güncelleme rehberi (PDF)](docs/tr/NAC-44.07.33.32-Guncelleme-Rehberi.pdf) |

## Kurulum sihirbazı

| 1. Yazılımı kontrol edin | 2. ESP32-S3'ü hazırlayın |
| :---: | :---: |
| ![Adım 1](docs/tr/adim-1.png) | ![Adım 2](docs/tr/adim-2.png) |
| **3. Araca bağlanın** | **4. Seçin ve kurun** |
| ![Adım 3](docs/tr/adim-3.png) | ![Adım 4](docs/tr/adim-4.png) |

<sub>Örnek veriyle Mac sihirbazı. Windows sihirbazında adımlar aynıdır.</sub>

## Yedek ve kaldırma

- **Önce yedek.** Kurulumdan önceki yedek alınamazsa hiçbir şey kurulmaz. Rehber, konum, şifre ve anahtar toplanmaz.
- **Kontrollü yama.** Dosyalar değişiklikten önce ve sonra doğrulanır, asılları araçta saklanır.
- **Fabrika Dönüşü.** Kurulu modülleri listeler; seçtiklerinizi ya da tümünü kaldırır.
- **Sağlık Kontrolü.** Hiçbir şeyi değiştirmeden aracın durumunu gösterir.

## Emeği geçenler

- Geliştiren: **ONEY** (`oneydev`, DS Türkiye Topluluğu).
- Açık kaynak PSA NAC projeleri `open-my-nac` ve `nac_unchained` üzerine kuruldu. Video çipiyle harita çözen bölüm PierreBebawy'ye aittir ([nac_unchained#77](https://github.com/Omelnyk55/nac_unchained/issues/77), PolyForm Noncommercial 1.0.0). Tüm lisanslar: [LICENSE](LICENSE).

> [!CAUTION]
> Bu bağımsız bir topluluk projesidir; Stellantis, PSA, DS Automobiles ya da Continental ile bağlantısı yoktur. Araç yazılımını değiştirmek kendi sorumluluğunuzdadır. İki yedeği de saklayın.
