import AppKit
import ApplicationServices

extension NSScreen {
    var kimlik: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Erişilebilirlik (AX) API'si üzerinden pencereleri okuyup taşıyan yardımcılar.
/// Not: AX koordinatları ana ekranın SOL-ÜST köşesinden başlar, AppKit ise SOL-ALT'tan.
final class PencereYonetici {
    static let shared = PencereYonetici()

    /// Bizden önce en son öne gelen uygulama (menü paneline tıklayınca odak bize geçebildiği için).
    private(set) var sonUygulama: NSRunningApplication?
    private let benimPid = ProcessInfo.processInfo.processIdentifier

    private init() {
        let on = NSWorkspace.shared.frontmostApplication
        if on?.processIdentifier != benimPid { sonUygulama = on }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] bildirim in
            guard let self,
                  let app = bildirim.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != self.benimPid else { return }
            self.sonUygulama = app
        }
    }

    // MARK: İzin

    @discardableResult
    static func izinVarMi(sor: Bool = false) -> Bool {
        let secenekler = ["AXTrustedCheckOptionPrompt": sor] as CFDictionary
        return AXIsProcessTrustedWithOptions(secenekler)
    }

    static func izinAyarlariniAc() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: AX okuma / yazma

    static func oku<T>(_ eleman: AXUIElement, _ ozellik: String) -> T? {
        var deger: CFTypeRef?
        guard AXUIElementCopyAttributeValue(eleman, ozellik as CFString, &deger) == .success,
              let deger else { return nil }
        return deger as? T
    }

    static func cerceve(_ pencere: AXUIElement) -> CGRect? {
        guard let konumDegeri: AXValue = oku(pencere, kAXPositionAttribute),
              let boyutDegeri: AXValue = oku(pencere, kAXSizeAttribute) else { return nil }
        var konum = CGPoint.zero
        var boyut = CGSize.zero
        AXValueGetValue(konumDegeri, .cgPoint, &konum)
        AXValueGetValue(boyutDegeri, .cgSize, &boyut)
        return CGRect(origin: konum, size: boyut)
    }

    /// Pencereyi verilen AX çerçevesine taşır. Boyut iki kez ayarlanır çünkü bazı uygulamalar
    /// yeni konuma geçmeden büyümeyi ekran sınırına göre kırpar.
    static func ayarla(_ pencere: AXUIElement, _ hedef: CGRect) {
        var konum = hedef.origin
        var boyut = hedef.size
        if let b = AXValueCreate(.cgSize, &boyut) {
            AXUIElementSetAttributeValue(pencere, kAXSizeAttribute as CFString, b)
        }
        if let k = AXValueCreate(.cgPoint, &konum) {
            AXUIElementSetAttributeValue(pencere, kAXPositionAttribute as CFString, k)
        }
        if let b = AXValueCreate(.cgSize, &boyut) {
            AXUIElementSetAttributeValue(pencere, kAXSizeAttribute as CFString, b)
        }
    }

    /// Pencereyi `hedef`e ~140 ms'de, yumuşak yavaşlayarak kaydırır. Uygulama yavaşsa (ilk adım > 25 ms)
    /// animasyonu bırakıp doğrudan son konuma atlar.
    static func kaydir(_ pencere: AXUIElement, _ hedef: CGRect, bitince: (() -> Void)? = nil) {
        guard let bas = cerceve(pencere), bas != hedef else { ayarla(pencere, hedef); bitince?(); return }
        let adim = 8
        func ara(_ t: CGFloat) -> CGRect {
            let e = 1 - pow(1 - t, 3)   // ease-out cubic
            return CGRect(x: bas.minX + (hedef.minX - bas.minX) * e,
                          y: bas.minY + (hedef.minY - bas.minY) * e,
                          width: bas.width + (hedef.width - bas.width) * e,
                          height: bas.height + (hedef.height - bas.height) * e).integral
        }
        let t0 = ProcessInfo.processInfo.systemUptime
        tekAyarla(pencere, ara(1.0 / CGFloat(adim)))
        if ProcessInfo.processInfo.systemUptime - t0 > 0.025 {
            ayarla(pencere, hedef); bitince?(); return
        }
        var i = 1
        Timer.scheduledTimer(withTimeInterval: 0.14 / Double(adim), repeats: true) { zaman in
            i += 1
            if i >= adim {
                zaman.invalidate()
                ayarla(pencere, hedef)
                bitince?()
            } else {
                tekAyarla(pencere, ara(CGFloat(i) / CGFloat(adim)))
            }
        }
    }

    /// Ara kareler için tek geçişli ayar (konum + boyut).
    private static func tekAyarla(_ pencere: AXUIElement, _ r: CGRect) {
        var konum = r.origin
        var boyut = r.size
        if let k = AXValueCreate(.cgPoint, &konum) {
            AXUIElementSetAttributeValue(pencere, kAXPositionAttribute as CFString, k)
        }
        if let b = AXValueCreate(.cgSize, &boyut) {
            AXUIElementSetAttributeValue(pencere, kAXSizeAttribute as CFString, b)
        }
    }

    /// AX penceresinin ekran sunucusu numarası (kaplamayı onun hemen altına koymak için).
    static func pencereNo(_ pencere: AXUIElement, cerceve r: CGRect) -> CGWindowID? {
        let pid = Self.pid(pencere)
        guard let liste = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        // Liste önden arkaya sıralı: ilk eşleşen en üstteki.
        for w in liste {
            guard (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let c = CGRect(dictionaryRepresentation: b as CFDictionary),
                  let no = (w[kCGWindowNumber as String] as? NSNumber)?.uint32Value else { continue }
            if abs(c.minX - r.minX) <= 2 && abs(c.minY - r.minY) <= 2 &&
               abs(c.width - r.width) <= 2 && abs(c.height - r.height) <= 2 { return no }
        }
        return nil
    }

    /// Pencere kapandıysa (veya uygulaması çıktıysa) false döner.
    static func gecerliMi(_ pencere: AXUIElement) -> Bool {
        var deger: CFTypeRef?
        let sonuc = AXUIElementCopyAttributeValue(pencere, kAXRoleAttribute as CFString, &deger)
        return sonuc != .invalidUIElement
    }

    static func kucultulmus(_ pencere: AXUIElement) -> Bool {
        (oku(pencere, kAXMinimizedAttribute) as Bool?) ?? false
    }

    static func pid(_ pencere: AXUIElement) -> pid_t {
        var p: pid_t = 0
        AXUIElementGetPid(pencere, &p)
        return p
    }

    func odakliPencere() -> AXUIElement? {
        var app = NSWorkspace.shared.frontmostApplication
        if app?.processIdentifier == benimPid { app = sonUygulama }
        guard let app else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        if let w: AXUIElement = Self.oku(axApp, kAXFocusedWindowAttribute) { return w }
        if let w: AXUIElement = Self.oku(axApp, kAXMainWindowAttribute) { return w }
        let hepsi: [AXUIElement]? = Self.oku(axApp, kAXWindowsAttribute)
        return hepsi?.first
    }

    /// AX koordinatındaki noktanın altında kalan pencere.
    static func pencere(noktada nokta: CGPoint) -> AXUIElement? {
        let sistem = AXUIElementCreateSystemWide()
        var eleman: AXUIElement?
        guard AXUIElementCopyElementAtPosition(sistem, Float(nokta.x), Float(nokta.y), &eleman) == .success,
              let eleman else { return nil }
        if (oku(eleman, kAXRoleAttribute) as String?) == kAXWindowRole { return eleman }
        return oku(eleman, kAXWindowAttribute)
    }

    // MARK: Koordinatlar

    static var anaYukseklik: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// AX <-> AppKit dönüşümü (dikey çevirme, iki yönde de aynı).
    static func cevir(_ r: CGRect) -> CGRect { Geometri.cevir(r, anaYukseklik: anaYukseklik) }

    static func ekran(icin axCerceve: CGRect) -> NSScreen? {
        let ekranlar = NSScreen.screens
        guard let i = Geometri.enCokOrtusen(cevir(axCerceve), ekranlar.map(\.frame)) else { return NSScreen.main }
        return ekranlar[i]
    }

    static func ekran(noktada nokta: CGPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(nokta, $0.frame, false) } ?? NSScreen.main
    }

    static func ekranBul(_ kimlik: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { $0.kimlik == kimlik }
    }

    /// Yerleşimin, verilen ekrandaki AX çerçevesi.
    static func hedef(_ yerlesim: Yerlesim, _ ekran: NSScreen) -> CGRect {
        Geometri.cerceve(Bolmeler.shared.oran(yerlesim, ekran.kimlik), kullanilabilir: cevir(ekran.visibleFrame))
    }

    // MARK: Kısayol / menü

    func kisayolla(_ yerlesim: Yerlesim) {
        guard Self.izinVarMi(sor: true) else { return }
        guard let w = odakliPencere(), let r = Self.cerceve(w), let ek = Self.ekran(icin: r) else {
            NSSound.beep()
            return
        }
        Bolmeler.shared.yerlestir(w, yerlesim, ek)
    }

    /// Menüdeki haritadan: son kullanılan uygulamanın penceresini bu ekrandaki bölmeye koy.
    func odakliyiYerlestir(_ yerlesim: Yerlesim, _ ekran: NSScreen) {
        guard Self.izinVarMi(sor: true), let w = odakliPencere() else { NSSound.beep(); return }
        Bolmeler.shared.yerlestir(w, yerlesim, ekran, animasyonlu: true)
    }

    /// Menüdeki haritadan: O EKRANDAKİ en öndeki pencereyi bölmeye koy (yoksa son kullanılanınki).
    func ondekiniYerlestir(_ yerlesim: Yerlesim, _ ekran: NSScreen) {
        guard Self.izinVarMi(sor: true) else { return }
        guard let w = Self.ondekiPencere(ekran) ?? odakliPencere() else { NSSound.beep(); return }
        Bolmeler.shared.yerlestir(w, yerlesim, ekran, animasyonlu: true)
    }

    /// Ekrandaki en öndeki normal pencere (pencere sunucusu sırası + AX eşleştirmesi).
    static func ondekiPencere(_ ekran: NSScreen) -> AXUIElement? {
        guard let liste = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        let ekranAX = cevir(ekran.frame)
        for w in liste {
            guard (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != getpid(),
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let c = CGRect(dictionaryRepresentation: b as CFDictionary),
                  c.width > 120, c.height > 80,
                  ekranAX.contains(CGPoint(x: c.midX, y: c.midY)) else { continue }
            let pencereler: [AXUIElement] = oku(AXUIElementCreateApplication(pid), kAXWindowsAttribute) ?? []
            if let eslesen = pencereler.first(where: {
                guard let r = cerceve($0) else { return false }
                return abs(r.minX - c.minX) <= 2 && abs(r.minY - c.minY) <= 2 && abs(r.width - c.width) <= 2
            }) { return eslesen }
        }
        return nil
    }

    func odakliyiSerbestBirak() {
        guard let w = odakliPencere() else { return }
        Bolmeler.shared.coz(pencere: w)
    }
}
