import AppKit
import SwiftUI

/// Sürükleme sırasında gösterilenler. Koordinatlar panelin (ekranın kullanılabilir alanının)
/// sol-üst köşesine göre noktadır.
final class KaplamaDurumu: ObservableObject {
    /// Düzendeki tüm bölmelerin çerçeveleri (silik ipuçları).
    @Published var bolmeler: [CGRect] = []
    /// Pencerenin oturacağı yer (hayalet). nil = hedef yok.
    @Published var hedef: CGRect?
    @Published var hedefAdi = ""
    @Published var ikon: NSImage?
    /// Hedefteki pencere kayacaksa (bölünme / yer değiştirme) onun gideceği yer ve adı.
    @Published var kayan: (CGRect, String)?
}

/// Sürükleme sırasında ekranda görünen, tıklamaları geçiren şeffaf panel.
/// Sürüklenen pencerenin HEMEN ALTINA yerleşir: pencere üstte ve net kalır.
final class KaplamaPenceresi {
    private let panel: NSPanel
    let durum = KaplamaDurumu()
    private var ekranID: CGDirectDisplayID?
    private var altindaOldugu: CGWindowID?

    init() {
        panel = NSPanel(contentRect: .zero,
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .normal
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: KaplamaGorunumu(durum: durum))
    }

    var gorunur: Bool { panel.isVisible }

    /// - Parameter ustundeki: sürüklenen pencerenin numarası; panel onun hemen altına konur.
    func goster(ekran: NSScreen, ustundeki: CGWindowID?) {
        let ilk = !panel.isVisible
        if ekranID != ekran.kimlik || ilk {
            panel.setFrame(ekran.visibleFrame, display: true)
            ekranID = ekran.kimlik
        }
        if let ustundeki {
            panel.level = .normal
            if ilk || altindaOldugu != ustundeki {
                panel.order(.below, relativeTo: Int(ustundeki))
                altindaOldugu = ustundeki
            }
        } else if ilk {
            // Pencere numarası bulunamadı: üstte dur ama sadece ince çizgiler/hayalet çiz (bulanıklık yok).
            panel.level = .floating
            panel.orderFrontRegardless()
        }
    }

    func gizle() {
        if panel.isVisible { panel.orderOut(nil) }
        durum.hedef = nil
        durum.kayan = nil
        ekranID = nil
        altindaOldugu = nil
    }
}

struct KaplamaGorunumu: View {
    @ObservedObject var durum: KaplamaDurumu
    private let yay = Animation.spring(response: 0.28, dampingFraction: 0.82)

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Silik bölme ipuçları: sadece ince çizgi.
            ForEach(Array(durum.bolmeler.enumerated()), id: \.offset) { _, r in
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1.5)
                    .frame(width: max(r.width - 16, 0), height: max(r.height - 16, 0))
                    .offset(x: r.minX + 8, y: r.minY + 8)
            }

            // Kayacak pencerenin yeni yeri: kesikli küçük hayalet.
            if let (r, ad) = durum.kayan {
                KayanHayalet(ad: ad)
                    .frame(width: max(r.width - 24, 0), height: max(r.height - 24, 0))
                    .offset(x: r.minX + 12, y: r.minY + 12)
                    .transition(.opacity)
            }

            // Hedef hayaleti: tek görünüm, bölmeler arasında yayla akar.
            if let r = durum.hedef {
                HedefHayalet(ad: durum.hedefAdi, ikon: durum.ikon)
                    .frame(width: max(r.width - 12, 0), height: max(r.height - 12, 0))
                    .offset(x: r.minX + 6, y: r.minY + 6)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(yay, value: durum.hedef)
        .animation(yay, value: durum.kayan?.0)
    }
}

struct HedefHayalet: View {
    let ad: String
    let ikon: NSImage?

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: 18, style: .continuous)
        ZStack {
            Color.clear
            HStack(spacing: 8) {
                if let ikon {
                    Image(nsImage: ikon).resizable().frame(width: 24, height: 24)
                }
                Text(ad).font(.callout.weight(.semibold))
                    .contentTransition(.interpolate)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .camEtkisi(kose: 20)
        }
        .camEtkisi(kose: 18, renk: .accentColor.opacity(0.5))
        .overlay(sekil.strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5))
        .shadow(color: Color.accentColor.opacity(0.25), radius: 18)
    }
}

struct KayanHayalet: View {
    let ad: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.05))
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            Label(ad, systemImage: "arrow.turn.down.right")
                .symbolRenderingMode(.hierarchical)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .camEtkisi(kose: 12)
        }
    }
}
