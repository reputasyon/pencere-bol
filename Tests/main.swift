import CoreGraphics
import Foundation

// Saf yerleşim hesaplarının birim testleri. Çalıştır: ./test.sh
// Gerçek bir 3 monitörlü kurulumdan alınmış düzen (Cocoa koordinatları):
//   ana  27" ana  çerçeve (0,0,2560,1440)     kullanılabilir (64,0,2496,1410)  (Dock solda)
//   sağ  24" sağda çerçeve (2560,181,1920,1080) kullanılabilir (2560,181,1920,1050)
//   üst  25" üstte çerçeve (379,1440,1920,1080) kullanılabilir (379,1440,1920,1050)

var gecen = 0, kalan: [String] = []
func kontrol(_ kosul: Bool, _ ad: String, _ ayrinti: @autoclosure () -> String = "") {
    if kosul { gecen += 1 } else { kalan.append(ad + (ayrinti().isEmpty ? "" : " — " + ayrinti())) }
}
func yakin(_ a: CGFloat, _ b: CGFloat, _ pay: CGFloat = 0.001) -> Bool { abs(a - b) <= pay }

let anaH: CGFloat = 1440
let ekranlarCocoa = [CGRect(x: 0, y: 0, width: 2560, height: 1440),
                     CGRect(x: 2560, y: 181, width: 1920, height: 1080),
                     CGRect(x: 379, y: 1440, width: 1920, height: 1080)]
let kullanilabilirCocoa = [CGRect(x: 64, y: 0, width: 2496, height: 1410),
                           CGRect(x: 2560, y: 181, width: 1920, height: 1050),
                           CGRect(x: 379, y: 1440, width: 1920, height: 1050)]
func vAX(_ i: Int) -> CGRect { Geometri.cevir(kullanilabilirCocoa[i], anaYukseklik: anaH) }

// MARK: Koordinatlar ve ekranlar
do {
    kontrol(vAX(2) == CGRect(x: 379, y: -1050, width: 1920, height: 1050), "üst monitör üstte: AX y negatif", "\(vAX(2))")
    kontrol(vAX(1) == CGRect(x: 2560, y: 209, width: 1920, height: 1050), "sağ monitör AX", "\(vAX(1))")
    kontrol(vAX(0) == CGRect(x: 64, y: 30, width: 2496, height: 1410), "ana ekran AX (menü çubuğu 30)", "\(vAX(0))")
    let r = CGRect(x: 100, y: 200, width: 300, height: 400)
    kontrol(Geometri.cevir(Geometri.cevir(r, anaYukseklik: anaH), anaYukseklik: anaH) == r, "çevirim gidiş-dönüş")

    // üst monitör'deki Downloads penceresi (AX) hangi ekranda?
    let downloads = Geometri.cevir(CGRect(x: 1459, y: -525, width: 840, height: 525), anaYukseklik: anaH)
    kontrol(Geometri.enCokOrtusen(downloads, ekranlarCocoa) == 2, "üst ekrandaki pencere → üst monitör")
    // İki ekrana taşan pencere: çoğu hangisindeyse o.
    let tasan = Geometri.cevir(CGRect(x: 2300, y: 300, width: 600, height: 400), anaYukseklik: anaH)
    kontrol(Geometri.enCokOrtusen(tasan, ekranlarCocoa) == 1, "taşan pencere → çoğunun olduğu sağ monitör")
    kontrol(Geometri.noktayiIceren(CGPoint(x: 3000, y: 600), ekranlarCocoa) == 1, "fare sağ monitör'de")
    kontrol(Geometri.noktayiIceren(CGPoint(x: 1000, y: 2000), ekranlarCocoa) == 2, "fare üst monitör'de (y > 1440)")
    kontrol(Geometri.noktayiIceren(CGPoint(x: 100, y: 2000), ekranlarCocoa) == nil, "ekran dışı boşluk → yok")
}

// MARK: Bölme çerçeveleri
do {
    let o = Olcu(ust: 0.496875, alt: 0.365625, y: 0.4952380952380953)   // üst monitördeki örnek düzen
    let su = Geometri.cerceve(Geometri.oran(.sagUst, o, tamBoyYariVar: false), kullanilabilir: vAX(2))
    kontrol(su == CGRect(x: 1333, y: -1050, width: 966, height: 520), "üst monitör sağ üst = video penceresinin yeri", "\(su)")
    let sa = Geometri.cerceve(Geometri.oran(.solAlt, o, tamBoyYariVar: false), kullanilabilir: vAX(2))
    kontrol(sa == CGRect(x: 379, y: -530, width: 702, height: 530), "üst monitör sol alt = Downloads'ın yeri", "\(sa)")
    // Üst ve alt satır bağımsız: üst çizgiyi oynatmak alt satırı değiştirmez.
    var o2 = o; o2.ust = 0.6
    kontrol(Geometri.oran(.solAlt, o2, tamBoyYariVar: false) == Geometri.oran(.solAlt, o, tamBoyYariVar: false),
            "4 çeyrek: üst satır çizgisi alt satırı oynatmaz")
    // Tam boy yarı varsa alt satır üst çizgiyi izler (üst üste binmesin).
    kontrol(yakin(Geometri.oran(.sagAlt, o, tamBoyYariVar: true).minX, o.ust), "tam boy yarı varken alt satır üst çizgiyi izler")
    kontrol(Geometri.sutunCizgisi(.solAlt, tamBoyYariVar: false) == .alt, "sol alt → alt çizgi")
    kontrol(Geometri.sutunCizgisi(.solAlt, tamBoyYariVar: true) == .ust, "sol alt + tam yarı → üst çizgi")
    kontrol(Geometri.sutunCizgisi(.sag, tamBoyYariVar: false) == .ust, "sağ yarı → üst çizgi")
    // Piksel düzeyinde: komşu bölmeler aynı kenarı paylaşır (boşluk/üst üste binme yok).
    for i in 0..<3 {
        let v = vAX(i)
        let px = Duzen.dortCeyrek.bolmeler.map { Geometri.cerceve(Geometri.oran($0, o, tamBoyYariVar: false), kullanilabilir: v) }
        let toplam = px.reduce(CGFloat(0)) { $0 + $1.width * $1.height }
        kontrol(toplam == v.width * v.height, "ekran \(i): 4 çeyrek pikseli pikseline doldurur", "\(toplam) vs \(v.width * v.height)")
    }
    // Bölmeler boşluksuz ve örtüşmesiz ekranı doldurur.
    for d in Duzen.allCases {
        let alanlar = d.bolmeler.map { Geometri.oran($0, o, tamBoyYariVar: false) }
        let toplam = alanlar.reduce(0) { $0 + $1.width * $1.height }
        kontrol(yakin(toplam, 1), "\(d.rawValue): bölmeler ekranı tam doldurur", "\(toplam)")
        for i in alanlar.indices { for j in alanlar.indices where j > i {
            let k = alanlar[i].intersection(alanlar[j])
            kontrol(k.isNull || k.width * k.height < 1e-9, "\(d.rawValue): bölmeler örtüşmez")
        } }
    }
}

// MARK: İsabet testi (sürükleyince hangi bölme)
do {
    let o = Olcu(ust: 0.3, alt: 0.7, y: 0.6)
    let adaylar = Duzen.dortCeyrek.bolmeler.map { ($0, Geometri.oran($0, o, tamBoyYariVar: false)) }
    kontrol(Geometri.bolme(CGPoint(x: 0.5, y: 0.3), adaylar) == .sagUst, "üst satırda x=0.5 → sağ üst (çizgi 0.3)")
    kontrol(Geometri.bolme(CGPoint(x: 0.5, y: 0.8), adaylar) == .solAlt, "alt satırda x=0.5 → sol alt (çizgi 0.7)")
    kontrol(Geometri.bolme(CGPoint(x: 1.0, y: 1.0), adaylar) == .sagAlt, "köşe (1,1) kırpılır → sağ alt")
    kontrol(Geometri.bolme(CGPoint(x: -0.2, y: 0.1), adaylar) == .solUst, "ekran dışı sol → sol üst")
}

// MARK: İç kenardan sürükleme
do {
    let e = CGRect(x: 0, y: 0, width: 960, height: 1050)
    kontrol(Geometri.icKenar(.sol, gercek: CGRect(x: 0, y: 0, width: 1200, height: 1050), beklenen: e)?.kenar == 1200,
            "sol pencere sağ kenarı → çizgi kayar")
    kontrol(Geometri.icKenar(.sol, gercek: CGRect(x: 100, y: 0, width: 860, height: 1050), beklenen: e) == nil,
            "sol pencere DIŞ kenarı → çizgi kaymaz (geri döner)")
    kontrol(Geometri.icKenar(.sol, gercek: CGRect(x: 50, y: 20, width: 960, height: 1050), beklenen: e) == nil,
            "taşıma (boyut aynı) → iç kenar değil")
    let sag = CGRect(x: 960, y: 0, width: 960, height: 1050)
    kontrol(Geometri.icKenar(.sag, gercek: CGRect(x: 800, y: 0, width: 1120, height: 1050), beklenen: sag)?.kenar == 800,
            "sağ pencere sol kenarı → çizgi kayar")
    let ust = CGRect(x: 0, y: 0, width: 960, height: 525)
    let r = Geometri.icKenar(.solUst, gercek: CGRect(x: 0, y: 0, width: 960, height: 700), beklenen: ust)
    kontrol(r?.dikey == false && r?.kenar == 700, "üst pencere alt kenarı → yatay çizgi")
    kontrol(Geometri.icKenar(.solUst, gercek: CGRect(x: 0, y: 0, width: 962, height: 527), beklenen: ust) == nil,
            "2 px yuvarlama (Terminal ızgarası) → hareket sayılmaz")
}

// MARK: En küçük boyut (küçülmeyen uygulamalar)
do {
    let v = CGSize(width: 1920, height: 1050)
    // Bir uygulama sağ altta, 492 px'ten kısa olmuyor → yatay çizgi en çok 1 - 492/1050.
    let s = Geometri.sinir(.sagAlt, enKucuk: CGSize(width: 0, height: 492), cizgi: .y, tamBoyYariVar: false, kullanilabilir: v)
    kontrol(yakin(s.enCok, 1 - 492.0 / 1050), "alttaki uygulama min yüksekliği yatay çizgiyi sınırlar")
    kontrol(yakin(Geometri.kirp(0.663, enAz: s.enAz, enCok: s.enCok), 1 - 492.0 / 1050),
            "tutamak 0.663'e çekilse de sınırda durur (geri sekme yok)")
    // Finder sağda 434 px'ten dar olmuyor.
    let f = Geometri.sinir(.sag, enKucuk: CGSize(width: 434, height: 0), cizgi: .ust, tamBoyYariVar: false, kullanilabilir: v)
    kontrol(yakin(Geometri.kirp(0.85, enAz: f.enAz, enCok: f.enCok), 1 - 434.0 / 1920), "sağdaki min genişlik → çizgi 0.774")
    // İki taraf da direnirse sol kazanır.
    let sol = Geometri.sinir(.sol, enKucuk: CGSize(width: 1200, height: 0), cizgi: .ust, tamBoyYariVar: false, kullanilabilir: v)
    let sg = Geometri.sinir(.sag, enKucuk: CGSize(width: 1000, height: 0), cizgi: .ust, tamBoyYariVar: false, kullanilabilir: v)
    kontrol(yakin(Geometri.kirp(0.5, enAz: max(sol.enAz, sg.enAz), enCok: min(sol.enCok, sg.enCok)), 1200.0 / 1920),
            "iki taraf direnirse sol kazanır")
    // Alt satırdaki pencerenin genişliği üst satır çizgisini etkilemez.
    let altta = Geometri.sinir(.solAlt, enKucuk: CGSize(width: 1080, height: 0), cizgi: .ust, tamBoyYariVar: false, kullanilabilir: v)
    kontrol(altta.enAz == 0 && altta.enCok == 1, "alt satır min genişliği üst çizgiyi sınırlamaz")
    kontrol(Geometri.kirp(0.01, enAz: 0, enCok: 1) == 0.15 && Geometri.kirp(0.99, enAz: 0, enCok: 1) == 0.85,
            "çizgi %15–%85 aralığında kalır")
}

// MARK: Bölünerek yer açma, çakışma, örtüşme
do {
    kontrol(Yerlesim.sag.bolunce(.sagAlt) == .sagUst, "sağ yarı + sağ alta bırak → sağ üste çekil")
    kontrol(Yerlesim.sol.bolunce(.solUst) == .solAlt, "sol yarı + sol üst → sol alta")
    kontrol(Yerlesim.tam.bolunce(.sol) == .sag, "tam + sol → sağ")
    kontrol(Yerlesim.sag.bolunce(.solAlt) == nil, "ilgisiz bölme → bölünme yok")
    kontrol(Yerlesim.tam.bolunce(.solUst) == nil, "tam + çeyrek → bölünme yok")
    kontrol(Geometri.cakisir(.sag, .sagAlt) && !Geometri.cakisir(.sagUst, .sagAlt), "çakışma")
    // Video penceresi sağ yarıyı %50'de kaplıyor, çizgi %56: yine de "sağ yarıdaki pencere" sayılır.
    let video = CGRect(x: 960, y: 0, width: 960, height: 1050)
    let sagYari = CGRect(x: 1080, y: 0, width: 840, height: 1050)
    kontrol(Geometri.ortusme(video, sagYari) >= 0.75, "yarıyı ~kaplayan serbest pencere yakalanır",
            "\(Geometri.ortusme(video, sagYari))")
    kontrol(Yerlesim.sag.ceyrek(ust: false) == .sagAlt, "2 yarı modunda alt üçte bir → çeyrek önerisi")
}

print("✓ \(gecen) kontrol geçti")
if !kalan.isEmpty {
    print("✗ \(kalan.count) kontrol kaldı:")
    kalan.forEach { print("  - \($0)") }
    exit(1)
}
