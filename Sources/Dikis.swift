import AppKit
import SwiftUI
import Combine

/// Sabit pencerelerin birleştiği çizgilerin (dikiş) üstünde duran, sürüklenebilen ince cam tutamaklar.
/// Dikey dikiş sola/sağa, yatay dikiş yukarı/aşağı çekilir; ilgili orta çizgi canlı güncellenir.
final class Dikisler {
    static let shared = Dikisler()

    /// Bir dikiş: hangi ekranda, hangi çizgiyi oynattığı ve hangi parça olduğu.
    /// (Anahtar konum içermez; çizgi kayınca panel yeniden yaratılmaz, sadece taşınır.)
    struct Dikis: Hashable {
        enum Yon { case dikey, yatay }
        enum Parca { case tamBoy, ustSatir, altSatir, yatay }
        let yon: Yon
        let ekranID: CGDirectDisplayID
        let cizgi: Bolmeler.Cizgi
        let parca: Parca
    }

    private var tutamaklar: [Dikis: DikisPaneli] = [:]
    private var abonelik: AnyCancellable?
    private var bekliyor = false
    private var izleyiciler: [Any] = []

    /// Bir pencere sürüklenirken tutamaklar tamamen gizlenir.
    var gizli = false {
        didSet { if gizli != oldValue { tutamaklar.values.forEach { $0.gizli = gizli } } }
    }

    func baslat() {
        // Tutamaklar görünmez durur; fare dikişe ~16 px yaklaşınca belirir.
        let yaklas: (NSEvent?) -> Void = { [weak self] _ in self?.yakinligiGuncelle() }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: yaklas) {
            izleyiciler.append(g)
        }
        if let y = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { e in yaklas(e); return e }) {
            izleyiciler.append(y)
        }
        abonelik = Bolmeler.shared.objectWillChange.sink { [weak self] _ in self?.guncellemeIste() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.guncellemeIste() }
        // Küçültme gibi bildirim gelmeyen değişiklikler için seyrek kontrol.
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard NSEvent.pressedMouseButtons == 0 else { return }
            self?.guncelle()
        }
        // Space değişince, uygulama gizlenince/açılınca da yeniden bak.
        let ws = NSWorkspace.shared.notificationCenter
        for ad in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didHideApplicationNotification,
                   NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didActivateApplicationNotification] {
            ws.addObserver(forName: ad, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.guncelle() }
            }
        }
        guncelle()
    }

    private func guncellemeIste() {
        guard !bekliyor else { return }
        bekliyor = true
        DispatchQueue.main.async { [weak self] in
            self?.bekliyor = false
            self?.guncelle()
        }
    }

    /// Hangi dikişlerin olması gerektiğini hesaplar, panelleri açar/kapatır/taşır.
    func guncelle() {
        let b = Bolmeler.shared
        var gerekli: [Dikis: CGRect] = [:]
        let gorunenler = Self.ekrandakiPencereler()

        for ekran in NSScreen.screens {
            let id = ekran.kimlik
            // Sadece şu an gerçekten görünen pencereler: başka Space'teki, gizlenmiş (⌘H) ya da
            // küçültülmüş pencerelerin dikişi gösterilmez.
            let burada = b.liste.filter { $0.ekranID == id && gorunur($0, ekranda: gorunenler) }.map(\.yerlesim)
            guard b.etkin, burada.count >= 2, !tamEkranVar(id) else { continue }
            let s = Set(burada)
            let v = ekran.visibleFrame
            let kalinlik: CGFloat = 12

            let o = b.olcu(id)
            let tamYari = b.tamBoyYariVar(id)
            func dikey(_ y0: CGFloat, _ y1: CGFloat, _ c: Bolmeler.Cizgi, _ parca: Dikis.Parca) {
                let x = v.minX + o[c] * v.width
                let r = CGRect(x: x - kalinlik / 2, y: v.maxY - y1 * v.height,
                               width: kalinlik, height: (y1 - y0) * v.height).insetBy(dx: 0, dy: 6)
                gerekli[Dikis(yon: .dikey, ekranID: id, cizgi: c, parca: parca)] = r
            }

            let solTam = s.contains(.sol), sagTam = s.contains(.sag)
            let ustSol = solTam || s.contains(.solUst), ustSag = sagTam || s.contains(.sagUst)
            let altSol = solTam || s.contains(.solAlt), altSag = sagTam || s.contains(.sagAlt)
            let ceyrekVar = !s.isDisjoint(with: [.solUst, .sagUst, .solAlt, .sagAlt])

            if solTam && sagTam && !ceyrekVar {
                dikey(0, 1, .ust, .tamBoy)
            } else {
                if ustSol && ustSag { dikey(0, o.y, .ust, .ustSatir) }
                if altSol && altSag { dikey(o.y, 1, tamYari ? .ust : .alt, .altSatir) }
            }

            // Yatay dikiş: üstte ve altta en az birer pencere varsa.
            let ustVar = !s.isDisjoint(with: [.ust, .solUst, .sagUst])
            let altVar = !s.isDisjoint(with: [.alt, .solAlt, .sagAlt])
            if ustVar && altVar {
                // Tam boy bir yarı varsa yatay dikiş sadece diğer sütunda.
                var x0: CGFloat = 0, x1: CGFloat = 1
                if solTam { x0 = o.ust }
                if sagTam { x1 = o.ust }
                let y = v.maxY - o.y * v.height
                let r = CGRect(x: v.minX + x0 * v.width, y: y - kalinlik / 2,
                               width: (x1 - x0) * v.width, height: kalinlik).insetBy(dx: 6, dy: 0)
                gerekli[Dikis(yon: .yatay, ekranID: id, cizgi: .y, parca: .yatay)] = r
            }
        }

        for (d, p) in tutamaklar where gerekli[d] == nil {
            p.kapat()
            tutamaklar[d] = nil
        }
        for (d, r) in gerekli {
            let p = tutamaklar[d] ?? DikisPaneli(dikis: d)
            p.gizli = gizli
            tutamaklar[d] = p
            p.goster(r)
        }
    }

    /// Pencere sunucusuna göre şu an ekranda görünen (pid, çerçeve) listesi.
    private static func ekrandakiPencereler() -> [(pid_t, CGRect)] {
        guard let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        return l.compactMap { w in
            guard (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let d = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: d as CFDictionary) else { return nil }
            return (pid, r)
        }
    }

    private func gorunur(_ b: Bolme, ekranda liste: [(pid_t, CGRect)]) -> Bool {
        guard let r = PencereYonetici.cerceve(b.pencere) else { return false }
        return liste.contains { $0.0 == b.pid && Geometri.yakin($0.1, r, pay: 3) }
    }

    private func yakinligiGuncelle() {
        let fare = NSEvent.mouseLocation
        for p in tutamaklar.values {
            let f = p.cerceve
            let yakin = p.dikis.yon == .dikey
                ? abs(fare.x - f.midX) <= 16 && fare.y >= f.minY - 8 && fare.y <= f.maxY + 8
                : abs(fare.y - f.midY) <= 16 && fare.x >= f.minX - 8 && fare.x <= f.maxX + 8
            p.yakin = yakin
        }
    }

    private func tamEkranVar(_ id: CGDirectDisplayID) -> Bool {
        Bolmeler.shared.liste.contains {
            $0.ekranID == id && ((PencereYonetici.oku($0.pencere, "AXFullScreen") as Bool?) ?? false)
        }
    }
}

final class TutamakDurumu: ObservableObject {
    @Published var ustunde = false
    @Published var surukleniyor = false
    @Published var yakin = false
}

/// Tek bir dikiş tutamağı: şeffaf, odak çalmayan panel.
final class DikisPaneli {
    let dikis: Dikisler.Dikis
    private let panel: NSPanel
    private let durum = TutamakDurumu()

    init(dikis: Dikisler.Dikis) {
        self.dikis = dikis
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        // Açıkça false: yoksa şeffaf pikseller tıklamayı alttaki pencereye geçirir (sadece hap tutulabilirdi).
        panel.ignoresMouseEvents = false

        let gorunum = TutamakGorunumu(durum: durum, dikey: dikis.yon == .dikey)
        let kap = TutamakKabi(dikis: dikis, durum: durum)
        let barindir = NSHostingView(rootView: gorunum)
        barindir.translatesAutoresizingMaskIntoConstraints = false
        kap.addSubview(barindir)
        NSLayoutConstraint.activate([
            barindir.leadingAnchor.constraint(equalTo: kap.leadingAnchor),
            barindir.trailingAnchor.constraint(equalTo: kap.trailingAnchor),
            barindir.topAnchor.constraint(equalTo: kap.topAnchor),
            barindir.bottomAnchor.constraint(equalTo: kap.bottomAnchor),
        ])
        panel.contentView = kap
    }

    var cerceve: CGRect { panel.frame }
    var yakin: Bool {
        get { durum.yakin }
        set { if durum.yakin != newValue { durum.yakin = newValue } }
    }
    var gizli = false {
        didSet { panel.alphaValue = gizli ? 0 : 1; panel.ignoresMouseEvents = gizli }
    }

    func goster(_ r: CGRect) {
        if panel.frame != r { panel.setFrame(r, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func kapat() { panel.orderOut(nil) }
}

/// Fare olaylarını kendisi alan kap (içindeki SwiftUI görünümü sadece çizer).
final class TutamakKabi: NSView {
    let dikis: Dikisler.Dikis
    let durum: TutamakDurumu
    private var sonGuncelleme: TimeInterval = 0

    init(dikis: Dikisler.Dikis, durum: TutamakDurumu) {
        self.dikis = dikis
        self.durum = durum
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var imlec: NSCursor { dikis.yon == .dikey ? .resizeLeftRight : .resizeUpDown }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { imlec.set() }
    override func mouseEntered(with event: NSEvent) { durum.ustunde = true; imlec.set() }
    override func mouseExited(with event: NSEvent) {
        durum.ustunde = false
        if !durum.surukleniyor { NSCursor.arrow.set() }
    }

    override func mouseDown(with event: NSEvent) {
        durum.surukleniyor = true
        imlec.set()
    }

    override func mouseDragged(with event: NSEvent) {
        imlec.set()
        let simdi = ProcessInfo.processInfo.systemUptime
        guard simdi - sonGuncelleme > 0.03 else { return }
        sonGuncelleme = simdi
        uygula()
    }

    override func mouseUp(with event: NSEvent) {
        uygula()
        Bolmeler.shared.sonFareSurukleme = ProcessInfo.processInfo.systemUptime
        durum.surukleniyor = false
        pbLog(String(format: "dikiş bırakıldı: \(dikis.cizgi.rawValue) %.3f", Bolmeler.shared.deger(dikis.cizgi, dikis.ekranID)))
    }

    private func uygula() {
        guard let ekran = PencereYonetici.ekranBul(dikis.ekranID) else { return }
        let v = ekran.visibleFrame
        let fare = NSEvent.mouseLocation
        let oran = dikis.yon == .dikey ? (fare.x - v.minX) / v.width : (v.maxY - fare.y) / v.height
        let yeni = Bolmeler.sinirla(oran)
        if abs(yeni - Bolmeler.shared.deger(dikis.cizgi, dikis.ekranID)) > 0.001 {
            Bolmeler.shared.ayarla(dikis.cizgi, dikis.ekranID, yeni, neden: "kullanıcı-canlı")
        }
    }
}

struct TutamakGorunumu: View {
    @ObservedObject var durum: TutamakDurumu
    let dikey: Bool

    var body: some View {
        let gorunur = durum.yakin || durum.ustunde || durum.surukleniyor
        let etkin = durum.ustunde || durum.surukleniyor
        let uzun: CGFloat = etkin ? 56 : 44
        ZStack {
            Color.clear
            Capsule()
                .fill(durum.surukleniyor ? Color.accentColor.opacity(0.9) : Color.white.opacity(etkin ? 0.7 : 0.45))
                .frame(width: dikey ? 4 : uzun, height: dikey ? uzun : 4)
                .camEtkisi(kose: 2, etkilesimli: true)
                .shadow(color: durum.surukleniyor ? Color.accentColor.opacity(0.8) : .black.opacity(0.3),
                        radius: durum.surukleniyor ? 6 : 2)
                .opacity(gorunur ? 1 : 0)
                .scaleEffect(gorunur ? 1 : 0.6)
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: gorunur)
        .animation(.easeOut(duration: 0.15), value: etkin)
    }
}
