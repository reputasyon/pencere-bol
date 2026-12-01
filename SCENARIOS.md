# PencereBöl — Senaryolar

Her davranış ve uç durum. Durum işaretleri:

- **✓ test**: `./test.sh` birim testiyle doğrulandı (saf hesap, GUI'siz)
- **✓ doğrulandı**: çalışan uygulamada fare kullanmadan doğrulandı (AX okuma, CGWindowList, günlük)
- **⚠ kullanıcı**: gerçek fareyle denenmesi gerekiyor
- **✗ sınır**: bilinen kısıt

Günlük: `log show --last 10m --predicate 'subsystem == "local.pencerebol"'`

## Tek pencere

| Senaryo | Beklenen | Durum |
|---|---|---|
| Ekranda tek pencere, normal boyut | Hiçbir şey sabitlenmez; açılışta da benimsenmez | ✓ doğrulandı (tek pencereli monitör benimsenmedi) |
| Tek pencere büyütülmüş (başlığa çift tıklama / Doldur) | Sabitse sabitliği kalkar, geri itilmez | ⚠ kullanıcı |
| Tek pencere macOS tam ekranında (yeşil düğme) | Sabitse sabitliği kalkar; haritada "Tam ekran: Uygulama" görünür | ✓ doğrulandı (harita), ⚠ kullanıcı (sabitliğin kalkması) |
| Sabit iki pencereden biri kapanınca kalan | Kalan pencere bölmesinde kalır, dikiş tutamağı gizlenir | ⚠ kullanıcı |
| Tek başına kalan sabit pencereyi ekrana yaymak | Haritada kutunun üstünde "Ekranı kapla" düğmesi; çift tık ya da sağ tık → Ekranı kapla. Pencere kullanılabilir alanı kaplar, sabitliği kalkar | ⚠ kullanıcı |

## Düzenler ve bırakma

| Senaryo | Beklenen | Durum |
|---|---|---|
| 2 yarı / 3 sütun / 4 çeyrek bölmeleri | Ekranı boşluksuz ve örtüşmesiz doldurur, piksel düzeyinde | ✓ test (3 monitörün hepsinde) |
| Sürüklerken hangi bölme seçili | Farenin konumu ve güncel çizgilerle doğru bölme | ✓ test |
| Sürüklenen pencere kaplamanın üstünde kalır | Kaplama pencerenin hemen altına girer | ⚠ kullanıcı (pencere numarası bulunamazsa günlükte "pencere no: yok") |
| Hayalet önizleme + bölme değişince titreşim | Yayla akar, trackpad'de tık | ⚠ kullanıcı |
| 12 px'ten az kıpırdama | Kaplama çıkmaz (tıklamalarda titreme olmaz) | ⚠ kullanıcı |
| ⌥ basılı bırakma | Kaplama kaybolur, pencere serbest kalır | ⚠ kullanıcı |
| Bölme dışına bırakma (sabit pencere) | Eski yerine döner | ⚠ kullanıcı |
| Bölünerek yer açma: sağ yarı + sağ alta bırak | Sağdaki pencere sağ üste çekilir | ✓ test (eşleme), ✓ doğrulandı (Finder ile, önceki turda) |
| Sabit olmayan, yarıyı ~kaplayan pencere + bölünme | O da yakalanıp kalan yarıya alınır | ✓ test (örtüşme ≥ %75) |
| Dolu bölmeye, başka bölmedeki sabit pencereyi bırakma | İkisi yer değiştirir | ⚠ kullanıcı |
| Haritada sağ tık → "X ile yer değiştir" | İki pencere yumuşakça yer değiştirir | ⚠ kullanıcı |
| Haritada bölmeye tıklama | O MONİTÖRDEKİ en öndeki pencere oraya gider | ⚠ kullanıcı |

## Çizgiler ve dikişler

| Senaryo | Beklenen | Durum |
|---|---|---|
| Dikey dikişi çekme | İki taraf canlı kayar | ✓ doğrulandı (önceki turda sentetik olayla; artık fare testi yok) |
| Yatay dikişi çekme | Üst/alt yükseklik canlı değişir; şeridin tamamı tutulabilir | ⚠ kullanıcı |
| 4 çeyrekte üst ve alt satır ayrı | Üst çizgi alt satırı oynatmaz | ✓ test |
| Tam boy yarı + karşıda iki çeyrek | Alt satır üst çizgiyi izler (üst üste binmez) | ✓ test |
| Pencerenin iç kenarından çekme | Çizgi kayar, komşu uyar | ✓ test (algılama), ⚠ kullanıcı |
| Pencerenin dış kenarından çekme | Geri döner | ✓ test |
| Uygulamanın kendi gecikmeli boyut değişikliği | Çizgi hareketi sanılmaz (yakında fare sürüklemesi şartı) | ✓ test (2 px yuvarlama) + kod |
| Dikiş görünürlüğü | Sadece fare ~16 px yaklaşınca belirir; pencere sürüklerken gizli | ⚠ kullanıcı |
| Başka Space, ⌘H ile gizlenmiş ya da küçültülmüş pencere | O pencerenin dikişi gösterilmez | ✓ doğrulandı (CGWindowList süzgeci), ⚠ kullanıcı |
| Her monitörün çizgileri ayrı | Bir ekrandaki ayar diğerini oynatmaz | ✓ doğrulandı (ekran başına kayıt: `olculer`) |

## Küçülmeyen uygulamalar

| Senaryo | Beklenen | Durum |
|---|---|---|
| Alttaki uygulama min yükseklikli (ör. 492 px) | Yatay çizgi sınırda durur, geri sekmez | ✓ test |
| Sağdaki uygulama min genişlikli (Finder 434 px) | Dikey çizgi kendiliğinden kayar | ✓ test, ✓ doğrulandı (önceki turda) |
| İki taraf da küçülmüyor | Sol/üst kazanır, sağ/alt kenara yaslanır | ✓ test |
| Alt satırdaki min genişlik | Üst satır çizgisini etkilemez | ✓ test |

## Uygulama ve pencere yaşam döngüsü

| Senaryo | Beklenen | Durum |
|---|---|---|
| Uygulama çıkar / pencere kapanır | Sadece o bölme boşalır, diğerleri olduğu gibi kalır | Kod incelendi, ⚠ kullanıcı |
| Küçültme / geri açma | Küçükken dokunulmaz, açılınca yerine döner | Kod incelendi, ⚠ kullanıcı |
| ⌘H ile gizleme | Pencereye dokunulmaz | Kod incelendi |
| Aynı uygulamanın iki penceresi | Her pencere ayrı sabitlenir (AX elemanı ile) | Kod incelendi, ⚠ kullanıcı |
| Başlığa çift tıklama / yeşil düğme / Pencere > Doldur | Fare sürüklemesi olmadan değişen sabit pencere bırakılır | Kod incelendi, ⚠ kullanıcı |
| Stage Manager | Dışarıdan gelen değişiklik → sabitlik bırakılır | ✗ sınır: denenmedi |

## Monitörler (örnek kurulum: 27" ana, 24" sağda, 25" üstte)

| Senaryo | Beklenen | Durum |
|---|---|---|
| Koordinat çevirimi (ana ekran yüksekliği) | üst monitör AX y = −1050, sağ monitör AX y = 209 | ✓ test (gerçek geometriyle) |
| Pencerenin hangi ekranda olduğu | En çok örtüştüğü ekran (iki ekrana taşan pencere dahil) | ✓ test |
| Farenin hangi ekranda olduğu | Doğru ekran; ekranlar arası boşlukta yok | ✓ test |
| Monitörler arası sürükleyip bölmeye bırakma | Sabitlik yeni ekrana taşınır | Kod incelendi, ⚠ kullanıcı |
| Monitör çıkarılınca | O ekrandaki sabit pencerelere dokunulmaz (eskiden ana ekrana itiliyordu, düzeltildi) | Kod incelendi |
| Monitör geri takılınca | Yeniden dizilir | ✗ sınır: macOS ekran kimliğini değiştirirse o pencereler serbest kalır |
| Menü haritası her monitörde | Gerçek pencereler, sabitler, tam ekran etiketi | ✓ doğrulandı (iki monitörde ekran görüntüsüyle) |

## Açılış, izin, kısayollar

| Senaryo | Beklenen | Durum |
|---|---|---|
| Yeniden açılınca | Bölmede duran pencereler yeniden sabitlenir (ekranda en az 2 pencere varsa) | ✓ doğrulandı (4 pencereli monitör) |
| Erişilebilirlik izni yok | Sakin uyarı kartı + "İzin ver"; hiçbir şey taşınmaz | Kod incelendi |
| Yeniden derleme sonrası izin | Apple Development imzası ile kalıcı | ✓ doğrulandı |
| ⌃⌥ kısayolları | Odaktaki pencereyi yerleştirir ve sabitler | ✓ doğrulandı (önceki turda) |
| Ana anahtar kapalı | Sürükleme, koruma ve dikişler durur | Kod incelendi, ⚠ kullanıcı |
