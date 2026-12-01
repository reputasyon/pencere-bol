import AppKit

/// Bir pencerenin başlık çubuğundan sürüklendiğini algılar, bölmeleri gösterir,
/// bırakınca pencereyi o bölmeye yerleştirip sabitler.
/// ⌥ (Option) basılıyken bırakırsan pencere serbest kalır.
final class Surukleme {
    static let shared = Surukleme()

    private var izleyiciler: [Any] = []
    private var aday: AXUIElement?
    private var baslangic: CGRect?
    private var surukleniyor = false
    private var boyutlandirma = false
    private var sonKontrol: TimeInterval = 0
    private let kaplama = KaplamaPenceresi()
    private var pencereNo: CGWindowID?
    private var ikon: NSImage?
    private var sonHedef: Yerlesim?

    func baslat() {
        let a = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in self?.basildi() }
        let b = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in self?.suruklendi() }
        let c = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in self?.birakildi() }
        let d = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] _ in
            if self?.surukleniyor == true { self?.guncelle() }
        }
        izleyiciler = [a, b, c, d].compactMap { $0 }
    }

    private func sifirla() {
        aday = nil
        baslangic = nil
        surukleniyor = false
        boyutlandirma = false
        pencereNo = nil
        ikon = nil
        sonHedef = nil
        kaplama.gizle()
        Dikisler.shared.gizli = false
    }

    private func basildi() {
        sifirla()
        guard Bolmeler.shared.etkin, Bolmeler.shared.surukleAktif, PencereYonetici.izinVarMi() else { return }
        let fare = NSEvent.mouseLocation
        let axNokta = CGPoint(x: fare.x, y: PencereYonetici.anaYukseklik - fare.y)
        guard let w = PencereYonetici.pencere(noktada: axNokta),
              PencereYonetici.pid(w) != getpid() else { return }
        aday = w
        baslangic = PencereYonetici.cerceve(w)
    }

    private func suruklendi() {
        guard let w = aday, let bas = baslangic, !boyutlandirma else { return }
        if !surukleniyor {
            let simdi = ProcessInfo.processInfo.systemUptime
            guard simdi - sonKontrol > 0.05 else { return }
            sonKontrol = simdi
            guard let r = PencereYonetici.cerceve(w) else { aday = nil; return }
            // 12 px kıpırdamadan bölme gösterme: tıklamalarda titreme olmasın.
            let tasindi = hypot(r.minX - bas.minX, r.minY - bas.minY) >= 12
            let ayniBoyut = abs(r.width - bas.width) < 2 && abs(r.height - bas.height) < 2
            guard ayniBoyut else { boyutlandirma = true; return } // kenardan boyutlandırıyor; bırakınca bakılır
            guard tasindi else { return }          // henüz kıpırdamadı (metin seçimi vb.)
            surukleniyor = true
            pencereNo = PencereYonetici.pencereNo(w, cerceve: r)
            ikon = NSRunningApplication(processIdentifier: PencereYonetici.pid(w))?.icon
            pbLog("sürükleme başladı (pencere no: \(pencereNo.map(String.init) ?? "yok"))")
        }
        guncelle()
    }

    private func guncelle() {
        let fare = NSEvent.mouseLocation
        guard !NSEvent.modifierFlags.contains(.option),
              let ekran = PencereYonetici.ekran(noktada: fare) else {
            // ⌥: serbest taşıma, hiçbir şey gösterme.
            kaplama.gizle()
            Dikisler.shared.gizli = false
            sonHedef = nil
            return
        }
        let b = Bolmeler.shared
        let hedef = bolme(fare, ekran)
        let id = ekran.kimlik
        let vAX = PencereYonetici.cevir(ekran.visibleFrame)
        func yerel(_ y: Yerlesim) -> CGRect {
            PencereYonetici.hedef(y, ekran).offsetBy(dx: -vAX.minX, dy: -vAX.minY)
        }

        let d = kaplama.durum
        let ipuclari = b.duzen.bolmeler.map(yerel)
        if d.bolmeler != ipuclari { d.bolmeler = ipuclari }

        if hedef != sonHedef {
            if hedef != nil {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            sonHedef = hedef
            d.hedef = hedef.map(yerel)
            d.hedefAdi = hedef?.baslik ?? ""
            d.ikon = ikon
            d.kayan = hedef.flatMap { kayacakYer($0, id) }.map { (yerel($0.0), $0.1) }
        }
        Dikisler.shared.gizli = true
        kaplama.goster(ekran: ekran, ustundeki: pencereNo)
    }

    /// Hedefte sabit bir pencere varsa bırakınca nereye kayacağı (bölünme veya yer değiştirme).
    private func kayacakYer(_ hedef: Yerlesim, _ id: CGDirectDisplayID) -> (Yerlesim, String)? {
        let b = Bolmeler.shared
        let benim = aday.flatMap { w in b.liste.first { CFEqual($0.pencere, w) } }
        for o in b.liste where o.ekranID == id && !(aday.map { CFEqual(o.pencere, $0) } ?? false) {
            if let kalan = o.yerlesim.bolunce(hedef) { return (kalan, o.uygulamaAdi) }
            if o.yerlesim == hedef, let benim, benim.ekranID == id { return (benim.yerlesim, o.uygulamaAdi) }
        }
        return nil
    }

    private func bolme(_ fare: CGPoint, _ ekran: NSScreen) -> Yerlesim? {
        let v = ekran.visibleFrame
        let nx = min(max((fare.x - v.minX) / v.width, 0), 0.9999)
        let ny = min(max((v.maxY - fare.y) / v.height, 0), 0.9999) // sol-üst kökenli
        let b = Bolmeler.shared
        guard let y = Geometri.bolme(CGPoint(x: nx, y: ny), b.duzen.bolmeler.map { ($0, b.oran($0, ekran.kimlik)) })
        else { return nil }
        return b.duzen == .ikiYari ? b.ceyrekOner(y, ny: ny, ekran: ekran, haric: aday) : y
    }

    private func birakildi() {
        if surukleniyor || boyutlandirma { Bolmeler.shared.sonFareSurukleme = ProcessInfo.processInfo.systemUptime }
        guard surukleniyor, let w = aday else {
            sifirla()
            // Kenar tutulurken farenin altındaki pencere komşu olabilir; sabitleri hemen kontrol et.
            Bolmeler.shared.denetle()
            return
        }
        let fare = NSEvent.mouseLocation
        let serbest = NSEvent.modifierFlags.contains(.option)
        let ekran = PencereYonetici.ekran(noktada: fare)
        let hedef = ekran.flatMap { bolme(fare, $0) }
        sifirla()

        if serbest {
            Bolmeler.shared.coz(pencere: w)
            return
        }
        guard let ekran, let hedef else { return }
        pbLog("bırakıldı: \(hedef.rawValue)")
        // Uygulama kendi sürükleme işini bitirsin, sonra yumuşakça yerine kaydır.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            Bolmeler.shared.yerlestir(w, hedef, ekran, animasyonlu: true)
        }
    }
}
