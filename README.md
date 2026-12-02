<p align="center">
  <img src="assets/icon.png" width="112" alt="Datefix">
</p>

<h1 align="center">Datefix</h1>

<p align="center">
  Fotoğraf ve videoların tarihini, dosya adındaki tarihe göre düzeltir.<br>
  Android uygulaması ve Windows masaüstü programı.
</p>

---

## Neden?

Telefon değiştirirken fotoğraf ve videolar yeni telefona aktarıldı. Aktarımdan sonra hepsinin tarihi aktarımın yapıldığı gün oldu. Galeri dosyaları bu tarihe göre sıraladığı için yıllar öncesine ait fotoğraflar en üstte, karışık bir sırada görünmeye başladı.

Oysa dosyaların çoğunun adında gerçek tarih zaten yazıyor:

```
IMG-20220610-WA0014.jpg   →  10 Haziran 2022
VID-20190124-WA0008.mp4   →  24 Ocak 2019
20180712_183015.jpg       →  12 Temmuz 2018, 18:30:15
```

Galeriler "çekim tarihi"ni dosyanın içindeki bilgiden okur: fotoğraflarda EXIF, videolarda MP4 başlığı. WhatsApp ile gelen fotoğraf ve videolarda bu bilgi hiç yoktur. Bu yüzden galeri, dosyanın telefona eklendiği günü gösterir. Datefix tarihi dosya adından okur ve hem dosyanın kendisine hem de dosya sistemine geri yazar.

## Ne yapar?

- **Tarihi dosya adından bulur.** Desteklenen biçimler:
  - `20220610_123456`, `IMG_20220610_123456`, `PXL_20220610_123456789`, `Screenshot_20220610-123456`
  - `2022-06-10-12-34-56`, `2022-06-10 12.34.56`
  - WhatsApp: `IMG-20220610-WA0014`. Adında saat olmadığı için 12:00 kabul edilir. Aynı günün dosyaları kendi aralarındaki sırayı korusun diye WA numarası saniye olarak eklenir.
  - Yalnızca gün: `20220610`, `2022-06-10`
  - Milisaniye zaman damgası: `FB_IMG_1654867200000`
- **Dosyanın içine çekim tarihi yazar.** Görüntü ve ses verisine dokunulmaz.
  - JPG'de EXIF yoksa, `DateTimeOriginal` alanını içeren küçük bir EXIF bloğu eklenir.
  - MP4, MOV ve 3GP videolarda `mvhd`, `tkhd` ve `mdhd` kutularındaki tarih alanları yerinde değiştirilir.
- **Dosya tarihlerini ayarlar.** Değiştirme tarihi her iki sürümde, oluşturma tarihi yalnızca Windows'ta değişir.
- **Gereksiz değişiklik yapmaz.** Tarihi zaten doğru günde olan dosyalara dokunmaz. Galeride görünmeyen klasörleri (`.nomedia` olanlar, ör. WhatsApp › Sent) atlar.
- **Geri alınabilir.** Her işlemden önce eski tarihler kaydedilir ve "Geri al" ile geri yüklenir.

## Android uygulaması

<p align="center"><img src="assets/screenshot-android.png" width="300" alt="Android ekranı"></p>

1. [Releases](../../releases) sayfasından `Datefix.apk` dosyasını indirip kurun. Telefon bilinmeyen kaynaktan kurulum için izin isteyebilir.
2. Uygulamayı açın ve **Tüm dosyalara erişim** iznini verin. Bu izin olmadan WhatsApp klasörlerindeki dosyaların tarihi değiştirilemez.
3. Klasörleri seçin. WhatsApp, Kamera ve Ekran görüntüleri gibi klasörler hazır gelir; listede olmayan bir klasörü **Başka klasör seç** ile ekleyebilirsiniz.
4. **Tara**'ya basın. Hangi dosyanın tarihinin neye değişeceği listelenir.
5. **Uygula**'ya basın.

Uygulama, bu izni gerektirdiği için Play Store'da yok.

## Windows masaüstü programı

<p align="center"><img src="assets/screenshot-desktop.png" width="820" alt="Masaüstü ekranı"></p>

Kurulum gerekmez; Windows'un kendi PowerShell'i ile çalışır.

1. Depoyu indirin ve `desktop/Datefix.bat` dosyasını çalıştırın.
2. Dosya ya da klasör ekleyin, veya pencereye sürükleyip bırakın.
3. Listeyi kontrol edin ve **İşaretlilere uygula**'ya basın.

### Telefondaki dosyaları bilgisayardan düzeltmek

Telefon USB ile bağlandığında Windows dosyaları MTP üzerinden gösterir ve bu şekilde dosya tarihi değiştirilemez. Datefix bunun yerine `adb` kullanır:

1. Telefonda **Geliştirici seçenekleri › USB hata ayıklama**'yı açın.
2. [Android Platform Tools](https://developer.android.com/tools/releases/platform-tools)'u indirin ve `platform-tools` klasörünü `Datefix.ps1`'in yanına koyun. Android SDK kuruluysa bu adıma gerek yok.
3. Programda **Telefondan ekle (USB)**'ye basın ve klasörleri seçin.

## Bilmekte fayda var

- **Önce yedek alın.** Datefix görüntü verisine dokunmuyor ve tarihleri geri alabiliyor, ama binlerce dosyada çalışmadan önce bir yedek almak iyi olur.
- **Galeri hemen güncellenmeyebilir.** Telefonun medya veritabanı değişiklikleri bazen hemen almaz. Özellikle `Android/media` altındaki WhatsApp klasörlerinde, telefonu yeniden başlatıp birkaç dakika beklemek gerekebilir.
- **Videoların boyutu 8 bayt artar.** Bazı galeriler (ör. Xiaomi Galeri), boyutu değişmeyen dosyayı yeniden okumuyor. Bu yüzden tarihi yazılan videonun sonuna 8 baytlık boş bir `free` kutusu eklenir. Bu MP4 standardında geçerli bir kutudur ve oynatıcılar onu atlar.
- **İçine yazılan çekim tarihi geri alınmaz.** "Geri al" yalnızca dosya tarihlerini eski haline döndürür.

## Kaynaktan derleme (Android)

Gradle gerekmez; Android SDK araçları (build-tools, platform) ve JDK 17 yeterlidir:

```powershell
cd android
.\build.ps1          # android\Datefix.apk
```

İlk derlemede `android\datefix.keystore` imza anahtarı oluşturulur. Şifre `DATEFIX_KS_PASS` ortam değişkeninden okunur.

İkon `assets/make-icon.ps1` ile üretilir. Script SVG, PNG, ICO ve Android vector dosyalarını aynı çizimden oluşturur.

## Lisans

[MIT](LICENSE)
