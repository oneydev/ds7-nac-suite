# DS 7 Crossback (NAC Wave 4 / `44.07.33.32_NAC-r0`) — Adım Adım Kurulum Rehberi (v2.1)

Bu rehber, 2018+ **DS 7 Crossback** aracınızda `44.07.33.32_NAC-r0` yazılımı üzerinde güvenli kurulum, sağlık kontrolü ve fabrika dönüşü adımlarını özetler.

---

## 1. Ön Koşullar ve Sürüm Gereksinimi
1. **Sürüm Gereksinimi:** Araç ekranında `Ayarlar → Sistem Ayarları → Sistem Konfigürasyonu → İncele` bölümündeki sürüme bakın:
   * **`44.07.33.32_NAC-r0`:** **Temel + Ek tüm özellikler** (Tam Ekran, 49 Hz, Kadran Haritası, Medya, Pinch-to-Zoom, Telefon Tuşu, Yeni Ses Çubuğu) eksiksiz kurulur.
   * **Diğer tüm sürümler** (`44.06.44.22`, `42.x` vb.): Kurulumdan önce **`44.07.33.32_NAC-r0`** sürümüne güncelleyin. Sihirbaz Adım 1 → **Güncelleme USB'si Hazırla**: boş FAT32 USB'ye yazılımı ve lisansı hazırlar. Araçta USB ile güncelleme yapılır (25–45 dakika; navigasyon haritası silinir). Resimli anlatım: `docs/NAC-44.07.33.32-Guncelleme-Rehberi.pdf`. `nac/kur.sh` hâlâ 44.06'yı kabul eder, ama artık önerilen yol değildir.
     * **Yazılım:** `MJBSU_ovip-int-firmware-version_001315031692686757.tar` — sihirbaz bu dosyayı kendisi indirir. Dosya adı mutlaka `MJBSU_` ile başlamalı. `PSA_ovip-int…44-07-33-32…` adlı dosyanın imzası bozuktur, araç "donanımla uyumsuz" hatası verebilir.
     * **Lisans (`.key`):** UIN, araçtan alınan `instkey_` dosyasının adındaki 20 hanedir; sihirbaz bunu USB'den kendisi okur. Lisans alınamazsa güncellemeye başlamayın.
     * Bu dosyayla güncellemenin başarılı olduğunu iki topluluk üyesi bildirdi (2026-12-28). Bu bizim testimiz değil, onların bildirimi.
2. **Erişim Donanımı:** `open-my-nac` yüklü **ESP32-S3 (16 MB Flash)** geliştirme kartı (ilk seferde Windows Sihirbazı'ndan tek tuşla hazırlanır).
3. **Kurulum Öncesi Araç Durumu:**
   * Vites **P** konumunda olsun.
   * Multimedya ekranında **Radyo** açık olsun.
   * Varsa harici **CarPlay USB dongle'ını** kurulum boyunca çıkarın.

---

## 2. Araca Bağlanma (`OPEN-MY-NAC`)
1. ESP32-S3 kartını aracın **CarPlay USB portuna** takın ve kontağı açın (~10 saniye bekleyin).
2. Araç Wi-Fi ayarından **`OPEN-MY-NAC`** ağına (`openmynac` şifresiyle) bağlanın. Kart üzerindeki LED sabit yeşile dönünce SSH erişimi açılmış olur.
3. Bilgisayarınızı (Windows veya Mac) da **`OPEN-MY-NAC`** (`openmynac`) Wi-Fi ağına bağlayın.

---

## 3. Kurulum

### Windows
* **`DS7-Kurulum-Sihirbazi.exe`** uygulamasını açın.
* **Adım 3**'te bağlantıyı doğrulayın (genellikle `192.168.4.4`).
* **Adım 4**'te kurmak istediğiniz özellikleri seçin *(önerilen DS 7 profili hazır işaretlidir)*, **"Seçili Modları Kur"** butonuna basın.
* **Zorunlu yedek:** sihirbaz önce IP'yi bulup araca SSH ile girer, sonra Masaüstüne `DS7-Yedek-1-TEMIZ-...tar.gz` alır. Bu yedek alınamazsa kurulum başlamaz. Kurulumdan sonra `DS7-Yedek-2-MODLU-...tar.gz` alınır. İkisini de saklayın.
* Kurulum bitince araç ekranı kendiliğinden yeniden başlar; elle bir şey yapmanız gerekmez. Ekran açılınca ESP32-S3'ü çıkarıp telefonunuzu/dongle'ınızı takın. Yeniden başlamazsa aracın telefon tuşunu 10 saniye basılı tutun.

### macOS
* **`mac_sihirbaz.command`** dosyasına çift tıklayın *(ilk seferde macOS uyarısı çıkarsa Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç deyin)*.
* Tarayıcıda açılan 4 adımlı **DS 7 Görsel Kurulum Sihirbazı**'ndan sürüm/UIN, ESP32-S3 hazırlama, otomatik araç bulma, modül seçimi, sağlık kontrolü ve fabrika dönüşünü tek tıkla yönetebilirsiniz.
* *(Alternatif olarak doğrudan Terminal'den hızlı kurulum için `mac_kur.command` da kullanılabilir.)*

### Doğrudan NAC Üzerinden (İleri Düzey)
```sh
# Varsayilan DS 7 iPhone/CarPlay profili:
sh nac/kur.sh

# Android Auto kullanicilari:
sh nac/kur.sh --phone=android

# Sadece ses cubugunu guncellemek icin:
sh nac/kur.sh --only=volume
```

---

## 4. Tek Tık Sağlık & Bakım Kontrolü
* **Windows:** Sihirbaz üst menüsündeki **"Sağlık Kontrolü"** butonuna basın.
* **macOS:** **`mac_durum.command`** dosyasına çift tıklayın.
* **NAC üzerinde:** `sh nac/durum.sh`

Bu araç hiçbir dosyayı değiştirmez; aktif modülleri, `/` ve `/mnt/mmc_ovip` bölümlerinin **salt-okunur (`ro`)** olduğunu, boş disk/RAM miktarını ve kalıcı yedeklerin durumunu tek ekranda gösterir.

---

## 5. Tek Tık Fabrika Dönüşü (Kaldırma)
* **Windows / macOS sihirbazı:** Üstteki **"Fabrika Dönüşü"** düğmesi araçta kurulu modülleri okuyup listeler; **"Seçilenleri Kaldır"** ya da **"Tümünü Kaldır"** seçin. 4. adımdaki kutucukları işaretleyip **"Seçilileri Kaldır"** da kullanılabilir.
* Kaldırma başarılı olursa araç ekranı kendiliğinden yeniden başlar; başlamazsa telefon tuşunu 10 saniye basılı tutun.
* **macOS:** **`mac_kaldir.command`** dosyasına çift tıklayın.
* **NAC üzerinde:** `sh nac/kaldir.sh` *(veya ör. sadece ses çubuğu için `sh nac/kaldir.sh --only=volume`)*.

---

## 6. Sık Sorulanlar
* **Kadranda solda müzik, sağda harita nasıl açılır?** Bu, aracın kendi **Kişisel (Personal)** kadran görünümüdür; bir kez ayarlanır:
  1. Dokunmatik ekranda **Ayarlar → SEÇENEKLER → Ön panel ayarları** bölümünü açın.
  2. Sol alana **Medya**, sağ alana **Navigasyon** seçip onaylayın. Yalnız müzik isterseniz sağ alanı boş seçenekte (**Sıfırlama** / Varsayılan) bırakın.
  3. Direksiyonun solundaki tekerleği çevirip **KİŞİSEL** (bazı araçlarda **Özel**) görünümü seçin. Telefon bağlı, haritası açık olsun. Menü adları araç diline göre biraz değişebilir.
* **Android Auto'da müzik hep haritayla yan yana mı açılıyor?** Yerleşime telefon, ekran genişliğine bakarak karar verir. v2.1 görüntüyü 1760 piksele indirdiği için müzik tek başına açılabilir (bir DS 7'de doğrulandı). Yine yan yana kalırsa telefondaki Android Auto ayarlarından **Uygulamalar için hızlı denetimleri göster** seçeneğini kapatıp deneyin.
* **Geri görüş kamerası neden bu pakette yok?** NAC kamera yamaları gece sürüşünde renk/kontrast taşması yapabildiği için aracın fabrika kamerasına hiç dokunulmamıştır.
* **Bekleme saati (`22`):** v2.0.4'te paketten çıkarıldı, gerçek araçta ekranda görünmüyordu. Eski sürümle kurduysanız `sh nac/kaldir.sh --only=standby` kaldırır.
* **Kadran haritasında takılma ya da renkli blok görürseniz:** `sh nac/kaldir.sh --only=smooth` haritayı eski yönteme döndürür.
* **Pinch-to-Zoom ileride NAC güncellemesi yaparken sorun çıkarır mı?** `nac/kur.sh` akıllı kontrol içerir; çekirdek güncellemesi öncesi `conn_DigitalIPodOut` yamasını otomatik stoğa çekip sonrasında tekrar uygular.
