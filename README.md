# Flightwall

macOS masaüstünde yakındaki uçakları gösteren bir menü çubuğu uygulaması. Uçaklar kuzey yukarı bakacak şekilde gerçek konumlarına yerleştirilir. Küçük Lucide uçakları uçuş yönüne döner. Öndeki noktalar hareket yönünü, arkadaki iz son ölçülen konumları gösterir.

## İlk çalıştırma

Uygulama macOS 14 ve üstünde çalışır. Derlemek için Xcode 26 veya üstü gerekir. macOS 26 ve üstünde kontrol paneli ve uçuş ayrıntı kartı sistemin Liquid Glass görünümünü kullanır. Bu klasörde:

```sh
./scripts/download-airline-logos.py   # airline logos from Wikimedia Commons (optional)
./scripts/download-tails.sh           # tail-fin badges from Soaring Symbols (optional, needs npm)
./scripts/build-app.sh
open .build/Flightwall.app
```

Logolar ve kuyruk rozetleri depoda yoktur, çünkü markalar sahiplerine aittir. İki betik onları yerel olarak indirir. Çalıştırmazsan uygulama yine açılır, havayolları rozetsiz gösterilir.

Uçaklar pencerelerin altında görünür. İlk açılışta **Konumumu Al** ile bir defalık konum iste veya enlem ve boylamı elle gir, ardından **Canlı Uçuşları Başlat**’ı seç. Başlangıç yarıçapı 25 NM, en fazla 250 NM. Menü çubuğundaki uçak simgesinden katmanı, izi, yenilemeyi ve çıkışı kontrol edebilirsin. Bir uçağa veya etiketine yaklaşık yarım saniye basılı tuttuğunda ayrıntı kartı açılır.

Katman şu anda ana ekranda çalışır. Ekranın ortası seçili konumdur; yarıçap ekranın kısa kenarına sığacak şekilde ölçeklenir, böylece uçaklar ekran dışında kalmaz. Yeni ölçümler arasındaki hareket, önceki ölçümden yeni ölçüme canlandırıldığı için kısa bir gecikmeyle görünür. Ekran uyuduğunda veya katman kapatıldığında veri toplama durur.

Ayrıntı kartı basılı tuttuğun uçağı takip eder. Hız ve irtifa yeni ölçüm geldiğinde değişir. Mesafe, ekranda canlandırılan konuma göre güncellenir. Burun yönü varsa `Heading` satırında `T` gerçek kuzeyi, `M` manyetik kuzeyi gösterir. Burun yönü bulunmadığında yerdeki hareket yönü `Track` olarak gösterilir. Kartta eşleşen logo veya kısa havayolu kodu yer alır. Uçak konturu, öndeki noktalar ve arkadaki iz aynı logo rengini kullanır.

## Özellikler

Her özellik **Ayarlar** penceresinden açılıp kapatılır. Ayarlar penceresinde görünüm değişiklikleri canlı önizlenir.

- **Masaüstü:** radar halkaları, havalimanları ve pistler (OurAirports, kamu malı veri; varsayılan kapalı), iz, Apple Maps zemini, uçak boyutu ve saydamlık, irtifaya göre renk, irtifa gölgesi, gece solukluğu, varış çizgisi, ekran paylaşımında gizleme.
- **Ayrıntı kartı:** havayolu logosu ve kuyruk rozeti, rota ve havalimanı adları, uçuş evresi, tahmini varış, Mach, IAS, hedef irtifa, rüzgâr, dış sıcaklık, squawk, askeri ve helikopter rozetleri, havayolunun ülkesinin bayrağı. Veri yoksa satır hiç gösterilmez. Kart satırlarının her biri Ayarlar > Kart’tan kapatılabilir.
- **Bildirimler:** acil durum squawk kodları, izleme listesi (uçak tipi, havayolu, çağrı kodu, istersen “tepemden geçerken”), isteğe bağlı sesli duyuru.
- **Menü çubuğu:** uçak sayısı ya da en yakın uçağın çağrı kodu, konum profilleri (ev, ofis), yakındaki uçaklar, bir uçağın kartını resim olarak kopyalama, son saati tekrar oynatma.
- **Kısayollar:** katmanı aç/kapat ve en yakın uçağın kartını göster. Varsayılan olarak kapalıdır. Seçtiğin tuş birleşimi başka bir uygulamayla çakışırsa o uygulamanın kısayolu çalışmayabilir; Ayarlar > Bildirim’den başka bir birleşim seç.
- **Eğlence:** uçak defteri (gördüğün tipler ve havayolları, yalnız bu Mac’te tutulur), günlük özet bildirimi.

## Gizlilik

Konumun ve yarıçapın yalnızca seçtiğin uçuş verisi kaynağına gönderilir. Uçak defteri, izleme listesi ve profiller bu Mac’te kalır; hiçbir hesap, izleme ya da analiz yoktur.

## Veri kaynakları

- [adsb.fi](https://adsb.fi/) yakındaki uçakların konumunu verir. Ayarlar > Genel’den [adsb.lol](https://www.adsb.lol/) (ODbL lisanslı açık veri) de seçilebilir; “Otomatik” modda adsb.fi hata verirse adsb.lol’a geçilir. İstekler seçtiğin koordinatları ve yarıçapı içerir. Normal aralık yaklaşık 15 saniyedir. Ayrıntı kartı açıkken yaklaşık 5 saniyede bir veri istenir. İstek sınırında belirtilen bekleme süresi uygulanır. [Kişisel kullanım şartları](https://github.com/adsbfi/opendata#terms)
- [ADSBdb](https://www.adsbdb.com/), çağrı koduyla olağan rotayı, havalimanı adlarını ve havayolunun ülkesini aramak için kullanılır. Sonuçlar 12 saat önbellekte tutulur.
- [OurAirports](https://ourairports.com/data/) büyük ve orta havalimanlarını ve pistlerini verir (kamu malı). Veri pakete gömülüdür; `scripts/build-airfields.py` ile yeniden üretilir.
- [Lucide Plane](https://lucide.dev/icons/plane) uçak konturu olarak kullanılır. Lisans bildirimi [ThirdPartyNotices.txt](ThirdPartyNotices.txt) dosyasında ve uygulama paketinde bulunur.

- [Planespotters](https://www.planespotters.net/) fotoğrafı yalnızca ayrıntı kartı basılı tutulurken istenir. Planespotters’ın istediği iletişim e-postasını sen girersin (Ayarlar > Genel). Boş bırakırsan fotoğraf istenmez, e-posta kodda yoktur.
- Havayolu logoları, [ThirdPartyNotices.txt](ThirdPartyNotices.txt) dosyasında listelenen Wikimedia Commons görsellerinden yerel olarak yüklenir.

## Testler

```sh
swift test
```

Uygulamayı kaldırmak için menüden **Çıkış** ile kapatıp `.app` paketini silebilirsin. Kaynak düzenlemek için `Package.swift` dosyasını Xcode’da açabilirsin.

## Lisans

Kaynak kod [MIT](LICENSE) lisanslıdır. Havayolu adları, logoları ve kuyruk görselleri sahiplerinin ticari markalarıdır ve bu lisansa dahil değildir. Uygulama kişisel kullanım içindir; [adsb.fi şartlarına](https://github.com/adsbfi/opendata#terms) uy.

## Language

The interface follows the system language: English by default, Turkish when macOS is set to Turkish. English uses aviation abbreviations on the detail card (ALT, GS, V/S, HDG, TRK, SQK).
