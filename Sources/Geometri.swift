import CoreGraphics

// Saf yerleşim hesapları: AppKit/AX'e dokunmaz, birim testleriyle doğrulanır (Tests/).
// Koordinatlar: "AX" = ana ekranın sol-üst köşesi kökenli, y aşağı doğru artar.
//               "Cocoa" = ana ekranın sol-alt köşesi kökenli, y yukarı doğru artar.

/// Bir ekranın orta çizgilerinden biri.
enum Cizgi: String, CaseIterable, Hashable {
    /// Üst satırın ve tam boy yarıların dikey çizgisi.
    case ust
    /// Alt satırın dikey çizgisi (4 çeyrekte üst/alt satır ayrı ayarlanır).
    case alt
    /// Yatay çizgi.
    case y
}

/// Bir ekranın çizgi konumları (0...1).
struct Olcu: Equatable {
    var ust: CGFloat = 0.5
    var alt: CGFloat = 0.5
    var y: CGFloat = 0.5
    subscript(c: Cizgi) -> CGFloat {
        get { switch c { case .ust: return ust; case .alt: return alt; case .y: return y } }
        set { switch c { case .ust: ust = newValue; case .alt: alt = newValue; case .y: y = newValue } }
    }
}

enum Geometri {
    static let enAzOran: CGFloat = 0.15
    static let enCokOran: CGFloat = 0.85

    static func sinirla(_ a: CGFloat) -> CGFloat { min(max(a, enAzOran), enCokOran) }

    /// AX <-> Cocoa çevirimi (iki yönde de aynı). Her zaman ANA ekranın yüksekliği kullanılır.
    static func cevir(_ r: CGRect, anaYukseklik: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: anaYukseklik - r.maxY, width: r.width, height: r.height)
    }

    /// Bir çerçevenin en çok örtüştüğü ekranın sırası (ekran çerçeveleri ve çerçeve aynı koordinatta).
    static func enCokOrtusen(_ c: CGRect, _ ekranlar: [CGRect]) -> Int? {
        func alan(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }
        var enIyi: (Int, CGFloat)?
        for (i, e) in ekranlar.enumerated() {
            let a = alan(e.intersection(c))
            if a > (enIyi?.1 ?? 0) { enIyi = (i, a) }
        }
        return enIyi?.0
    }

    /// Bir noktayı içeren ekranın sırası.
    static func noktayiIceren(_ p: CGPoint, _ ekranlar: [CGRect]) -> Int? {
        ekranlar.firstIndex { $0.contains(p) }
    }

    /// Tam boy sol/sağ yarı varsa alt satır üst çizgiyi izler.
    static func oran(_ y: Yerlesim, _ o: Olcu, tamBoyYariVar: Bool) -> CGRect {
        y.oran(ayrac: o.ust, ayracAlt: tamBoyYariVar ? o.ust : o.alt, ayracY: o.y)
    }

    /// Oranı, ekranın kullanılabilir alanında (AX) piksel çerçevesine çevirir.
    /// Kenarlar tek tek yuvarlanır: komşu bölmeler aynı piksel çizgisini paylaşır (1 px üst üste binme
    /// ya da boşluk olmaz; `.integral` dışa yuvarladığı için 1 px taşırıyordu).
    static func cerceve(_ oran: CGRect, kullanilabilir v: CGRect) -> CGRect {
        let x0 = (v.minX + oran.minX * v.width).rounded()
        let x1 = (v.minX + oran.maxX * v.width).rounded()
        let y0 = (v.minY + oran.minY * v.height).rounded()
        let y1 = (v.minY + oran.maxY * v.height).rounded()
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Yerleşimin sütun genişliğini belirleyen çizgi.
    static func sutunCizgisi(_ y: Yerlesim, tamBoyYariVar: Bool) -> Cizgi {
        y.altSatirCeyrek && !tamBoyYariVar ? .alt : .ust
    }

    /// Ekranın sol-üst kökenli 0...1 noktasındaki bölme (sırayla ilk tutan).
    static func bolme(_ n: CGPoint, _ adaylar: [(Yerlesim, CGRect)]) -> Yerlesim? {
        let p = CGPoint(x: min(max(n.x, 0), 0.9999), y: min(max(n.y, 0), 0.9999))
        return adaylar.first { $0.1.contains(p) }?.0
    }

    /// Sabit pencerenin gerçek çerçevesi `r`, beklenen `e`: sadece iç (orta çizgiye bakan) kenar oynadıysa
    /// hangi eksende ve yeni kenar konumu. Dış kenar veya taşıma → nil.
    static func icKenar(_ y: Yerlesim, gercek r: CGRect, beklenen e: CGRect, pay t: CGFloat = 4)
        -> (dikey: Bool, kenar: CGFloat)? {
        if abs(r.width - e.width) > t {
            if y.solTaraf, abs(r.minX - e.minX) <= t, abs(r.maxX - e.maxX) > t { return (true, r.maxX) }
            if y.sagTaraf, abs(r.maxX - e.maxX) <= t, abs(r.minX - e.minX) > t { return (true, r.minX) }
        }
        if abs(r.height - e.height) > t {
            if y.ustTaraf, abs(r.minY - e.minY) <= t, abs(r.maxY - e.maxY) > t { return (false, r.maxY) }
            if y.altTaraf, abs(r.maxY - e.maxY) <= t, abs(r.minY - e.minY) > t { return (false, r.minY) }
        }
        return nil
    }

    /// Bir pencere için çizgi sınırları: bu yerleşimdeki pencere en az `m` büyüklüğünde olmalı.
    /// Döner: çizginin en az / en çok olabileceği değer.
    static func sinir(_ y: Yerlesim, enKucuk m: CGSize, cizgi c: Cizgi, tamBoyYariVar: Bool,
                      kullanilabilir v: CGSize) -> (enAz: CGFloat, enCok: CGFloat) {
        var enAz: CGFloat = 0, enCok: CGFloat = 1
        if c == .y {
            guard m.height > 0 else { return (0, 1) }
            if y.ustTaraf { enAz = m.height / v.height }
            if y.altTaraf { enCok = 1 - m.height / v.height }
        } else {
            guard m.width > 0, sutunCizgisi(y, tamBoyYariVar: tamBoyYariVar) == c else { return (0, 1) }
            if y.solTaraf { enAz = m.width / v.width }
            if y.sagTaraf { enCok = 1 - m.width / v.width }
        }
        return (enAz, enCok)
    }

    /// İstenen çizgi değerini sınırlara ve genel aralığa kırpar. Çakışmada sol/üst (en az) kazanır.
    static func kirp(_ deger: CGFloat, enAz: CGFloat, enCok: CGFloat) -> CGFloat {
        sinirla(max(min(deger, enCok), enAz))
    }

    /// İki çerçevenin kesişim/birleşim oranı (0...1).
    static func ortusme(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let k = a.intersection(b)
        guard !k.isNull else { return 0 }
        let ka = k.width * k.height
        return ka / (a.width * a.height + b.width * b.height - ka)
    }

    static func yakin(_ a: CGRect, _ b: CGRect, pay: CGFloat = 2) -> Bool {
        abs(a.minX - b.minX) <= pay && abs(a.minY - b.minY) <= pay &&
        abs(a.width - b.width) <= pay && abs(a.height - b.height) <= pay
    }

    /// İki yerleşim çakışıyor mu (sabit oranlarla).
    static func cakisir(_ a: Yerlesim, _ b: Yerlesim) -> Bool {
        let k = a.oran.intersection(b.oran)
        return !k.isNull && k.width * k.height > 0.01
    }
}
