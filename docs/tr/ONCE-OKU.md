# Önce oku — sıfırdan kurulum (DS 7 Crossback, 44.07.33.32)

> Kurulum yalnız 44.07.33.32 üzerinde yapılır. Hata çıkarsa durun, tekrar tekrar kurmayın.

## 1. Evde
1. Zip'i klasöre çıkarın. Zip'in içinden çalıştırmayın.
2. Araç ekranında **Ayarlar → Sistem Ayarları → Sistem Konfigürasyonu → İncele** yolundan sürüme bakın. `44.07.33.32` olmalı. Başka sürümse (44.06, 42.x vb.) kurmayın; sihirbazın **Sürümüm daha eski** bölümündeki **Güncelleme USB'si Hazırla** ile önce aracı 44.07.33.32'ye güncelleyin.
3. Bir **ESP32-S3 (16 MB)** kartı bilgisayara takın.
4. Windows: `DS7-Kurulum-Sihirbazi.exe`, Mac: `mac_sihirbaz.command`. **Adım 2**'de kartı hazırlayın (internet gerekir). Kart daha önce hazırlandıysa atlayın.

**Mac kullanıyorsanız bunları evde, internet varken yapın:**
- "Açılmadı / Not Opened" penceresi çıkarsa **Bitti** deyin, **Çöp Sepetine Taşı demeyin**. Sonra **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç**.
- "Komut satırı geliştirici araçları" sorulursa **Yükle** deyin, bitince dosyayı yeniden açın.
- Kurulum boyunca MacBook'un kapağını kapatmayın.

## 2. Araçta bağlantı
1. Açık havada motoru çalıştırın, vites **P**. İş bitene kadar motoru kapatmayın.
2. CarPlay dongle'ını ve telefonu USB'den çıkarın, radyo ekranını açın.
3. ESP32 kartını aracın CarPlay USB girişine takın, 10 saniye bekleyin.
4. **Araç ekranındaki** Wi-Fi ayarından `OPEN-MY-NAC` ağına bağlanın (şifre `openmynac`).
5. Karttaki ışık turuncu yanıp söner, **sabit yeşil** olunca hazırdır.
6. **Bilgisayarı da** aynı Wi-Fi'a bağlayın. İnternetin gitmesi normal.

## 3. Kurulum
1. Sihirbazda **Adım 3**: aracı bulun. "Araca SSH ile girildi" yazmalı.
2. **Adım 4**: seçimleri olduğu gibi bırakın, **Seçili Modları Kur** deyin. Android kullanıyorsanız "Android" düğmesine basın.
3. Sihirbaz sırayla temiz yedek alır, kurar ve modlu yedek alır. Temiz yedek alınamazsa kurulum başlamaz. Bilgisayarı uyku moduna sokmayın.
4. "Başarıyla kuruldu" yazınca araç ekranı kendiliğinden yeniden başlar. Yeniden başlamazsa aracın telefon tuşunu 10 saniye basılı tutun.
5. Ekran açılınca kartı çıkarın, telefonu ya da dongle'ı takın, CarPlay'i deneyin.

## 4. Yedekler ve sorun bildirme
Masaüstündeki iki dosyayı saklayın, herkese açık yerde paylaşmayın:
- `DS7-Yedek-1-TEMIZ-....tar.gz`
- `DS7-Yedek-2-MODLU-....tar.gz`

Hata çıkarsa sihirbazın altındaki **Teknik Günlük** yazısının tamamını kopyalayıp [GitHub'da Issue açın](https://github.com/oneydev/ds7-nac-suite/issues). UIN kodunuzu ve yedek dosyalarınızı eklemeyin.
Geri dönmek için aynı bağlantıyla sihirbazda **Fabrika Dönüşü** düğmesine basın; kurulu modüllerden istediklerinizi ya da tümünü kaldırabilirsiniz. Bitince araç ekranı kendiliğinden yeniden başlar.
