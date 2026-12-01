import Foundation
import CoreGraphics
import Carbon.HIToolbox

/// Bir pencerenin ekranda alabileceği yerler.
/// `oran`, ekranın kullanılabilir alanında (menü çubuğu ve Dock hariç) sol-üst köşeden ölçülen 0...1 oranlarıdır.
enum Yerlesim: String, CaseIterable, Identifiable, Codable {
    case sol, sag, ust, alt
    case solUst, sagUst, solAlt, sagAlt
    case solUcte, ortaUcte, sagUcte
    case tam, orta

    var id: String { rawValue }

    var baslik: String {
        switch self {
        case .sol: return "Sol yarı"
        case .sag: return "Sağ yarı"
        case .ust: return "Üst yarı"
        case .alt: return "Alt yarı"
        case .solUst: return "Sol üst"
        case .sagUst: return "Sağ üst"
        case .solAlt: return "Sol alt"
        case .sagAlt: return "Sağ alt"
        case .solUcte: return "Sol üçte bir"
        case .ortaUcte: return "Orta üçte bir"
        case .sagUcte: return "Sağ üçte bir"
        case .tam: return "Tam ekran"
        case .orta: return "Ortala"
        }
    }

    var kisaAd: String {
        switch self {
        case .sol: return "Sol"
        case .sag: return "Sağ"
        case .ust: return "Üst"
        case .alt: return "Alt"
        case .solUst: return "Sol üst"
        case .sagUst: return "Sağ üst"
        case .solAlt: return "Sol alt"
        case .sagAlt: return "Sağ alt"
        case .solUcte: return "Sol"
        case .ortaUcte: return "Orta"
        case .sagUcte: return "Sağ"
        case .tam: return "Tam"
        case .orta: return "Orta"
        }
    }

    var oran: CGRect {
        let t: CGFloat = 1.0 / 3.0
        switch self {
        case .sol: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .sag: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .ust: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .alt: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .solUst: return CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .sagUst: return CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .solAlt: return CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .sagAlt: return CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .solUcte: return CGRect(x: 0, y: 0, width: t, height: 1)
        case .ortaUcte: return CGRect(x: t, y: 0, width: t, height: 1)
        case .sagUcte: return CGRect(x: 2 * t, y: 0, width: t, height: 1)
        case .tam: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .orta: return CGRect(x: 0.15, y: 0.1, width: 0.7, height: 0.8)
        }
    }

    /// Orta çizgilerin 0...1 konumlarıyla oran: `a` üst satırın (ve tam boy yarıların) sütun çizgisi,
    /// `a2` alt satırın sütun çizgisi, `b` yatay çizgi.
    func oran(ayrac a: CGFloat, ayracAlt a2: CGFloat, ayracY b: CGFloat) -> CGRect {
        switch self {
        case .sol: return CGRect(x: 0, y: 0, width: a, height: 1)
        case .sag: return CGRect(x: a, y: 0, width: 1 - a, height: 1)
        case .ust: return CGRect(x: 0, y: 0, width: 1, height: b)
        case .alt: return CGRect(x: 0, y: b, width: 1, height: 1 - b)
        case .solUst: return CGRect(x: 0, y: 0, width: a, height: b)
        case .sagUst: return CGRect(x: a, y: 0, width: 1 - a, height: b)
        case .solAlt: return CGRect(x: 0, y: b, width: a2, height: 1 - b)
        case .sagAlt: return CGRect(x: a2, y: b, width: 1 - a2, height: 1 - b)
        default: return oran
        }
    }

    /// Bu yerdeki pencerenin içine `yeni` bırakılınca bu pencerenin çekileceği kalan parça.
    func bolunce(_ yeni: Yerlesim) -> Yerlesim? {
        switch (self, yeni) {
        case (.sag, .sagAlt): return .sagUst
        case (.sag, .sagUst): return .sagAlt
        case (.sol, .solAlt): return .solUst
        case (.sol, .solUst): return .solAlt
        case (.ust, .solUst): return .sagUst
        case (.ust, .sagUst): return .solUst
        case (.alt, .solAlt): return .sagAlt
        case (.alt, .sagAlt): return .solAlt
        case (.tam, .sol): return .sag
        case (.tam, .sag): return .sol
        case (.tam, .ust): return .alt
        case (.tam, .alt): return .ust
        default: return nil
        }
    }

    /// Bir yarının üst/alt veya sol/sağ çeyreği (2 yarı düzeninde üst üste koymak için).
    func ceyrek(ust: Bool) -> Yerlesim? {
        switch self {
        case .sol: return ust ? .solUst : .solAlt
        case .sag: return ust ? .sagUst : .sagAlt
        default: return nil
        }
    }

    var solTaraf: Bool { [.sol, .solUst, .solAlt].contains(self) }
    var sagTaraf: Bool { [.sag, .sagUst, .sagAlt].contains(self) }
    var ustTaraf: Bool { [.ust, .solUst, .sagUst].contains(self) }
    var altSatirCeyrek: Bool { self == .solAlt || self == .sagAlt }
    var altTaraf: Bool { [.alt, .solAlt, .sagAlt].contains(self) }

    /// Kısayol tuşu (hepsi ⌃⌥ ile birlikte).
    var tus: Int {
        switch self {
        case .sol: return kVK_LeftArrow
        case .sag: return kVK_RightArrow
        case .ust: return kVK_UpArrow
        case .alt: return kVK_DownArrow
        case .solUst: return kVK_ANSI_U
        case .sagUst: return kVK_ANSI_I
        case .solAlt: return kVK_ANSI_J
        case .sagAlt: return kVK_ANSI_K
        case .solUcte: return kVK_ANSI_D
        case .ortaUcte: return kVK_ANSI_F
        case .sagUcte: return kVK_ANSI_G
        case .tam: return kVK_Return
        case .orta: return kVK_ANSI_C
        }
    }

    var tusSimgesi: String {
        switch self {
        case .sol: return "←"
        case .sag: return "→"
        case .ust: return "↑"
        case .alt: return "↓"
        case .solUst: return "U"
        case .sagUst: return "I"
        case .solAlt: return "J"
        case .sagAlt: return "K"
        case .solUcte: return "D"
        case .ortaUcte: return "F"
        case .sagUcte: return "G"
        case .tam: return "↩"
        case .orta: return "C"
        }
    }

    var kisayolMetni: String { "⌃⌥" + tusSimgesi }
}

/// Sürükle-bırak sırasında ekranda görünen bölme düzeni.
enum Duzen: String, CaseIterable, Identifiable {
    case ikiYari, ucSutun, dortCeyrek

    var id: String { rawValue }

    var baslik: String {
        switch self {
        case .ikiYari: return "2 yarı"
        case .ucSutun: return "3 sütun"
        case .dortCeyrek: return "4 çeyrek"
        }
    }

    var bolmeler: [Yerlesim] {
        switch self {
        case .ikiYari: return [.sol, .sag]
        case .ucSutun: return [.solUcte, .ortaUcte, .sagUcte]
        case .dortCeyrek: return [.solUst, .sagUst, .solAlt, .sagAlt]
        }
    }
}
