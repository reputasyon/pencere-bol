import AppKit
import SwiftUI
import os

/// Bir bölmeye sabitlenmiş pencere.
struct Bolme: Identifiable {
    let id = UUID()
    var pencere: AXUIElement
    var pid: pid_t
    var uygulamaAdi: String
    var yerlesim: Yerlesim
    var ekranID: CGDirectDisplayID
    /// Uygulamanın gerçekte kabul ettiği çerçeve (ör. minimum boyut, Terminal satır ızgarası).
    var kabulEdilen: CGRect?
    /// Kaç kez taşındı ve hâlâ oturması bekleniyor (bazı uygulamalar boyutu gecikmeli uygular).
    /// 0 = beklemiyor. İki denemede de oturmazsa uygulama o boyutu reddediyor sayılır.
    var deneme = 0
    /// Uygulamanın inmediği en küçük boyut (öğrenilince).
    var enKucuk: CGSize?
}

private let gunluk = Logger(subsystem: "local.pencerebol", category: "app")
func pbLog(_ s: String) { gunluk.notice("PencereBol: \(s, privacy: .public)") }

/// Sabit pencereleri tutar ve yerlerinden oynarlarsa geri koyar.
/// Kurallar:
///  - Bir pencere bölmeye bırakılınca orada sabit kalır; elle oynatılırsa geri döner.
///  - Pencere kapanırsa / uygulama çıkarsa sadece o bölme boşalır, diğerleri olduğu gibi kalır.
///  - Dolu bir bölmeye başka bölmedeki pencere bırakılırsa ikisi yer değiştirir.
///  - Orta çizgiler (ekran başına: üst/alt satır dikey çizgisi ve yatay çizgi) iç kenardan sürüklenerek veya menüden ayarlanır;
///    küçülmeyen uygulamalar için kendiliğinden kayar.
final class Bolmeler: ObservableObject {
    static let shared = Bolmeler()

    @Published private(set) var liste: [Bolme] = []
    @Published var duzen: Duzen {
        didSet { UserDefaults.standard.set(duzen.rawValue, forKey: "duzen") }
    }
    @Published var surukleAktif: Bool {
        didSet { UserDefaults.standard.set(surukleAktif, forKey: "surukleAktif") }
    }
    /// Ana anahtar: kapalıyken ne sürükle-bırak ne koruma ne dikiş tutamağı çalışır.
    @Published var etkin: Bool {
        didSet { UserDefaults.standard.set(etkin, forKey: "etkin") }
    }

    /// Orta çizgiler HER EKRAN İÇİN AYRI tutulur (bir monitördeki ayar diğerini oynatmasın).
    typealias Cizgi = PencereBol.Cizgi
    typealias Olcu = PencereBol.Olcu
    @Published private(set) var olculer: [CGDirectDisplayID: Olcu] = [:]

    static func sinirla(_ a: CGFloat) -> CGFloat { Geometri.sinirla(a) }

    private var zamanlayici: Timer?
    private var uyarlaniyor = false
    private var sessizKadar: TimeInterval = 0
    /// Son fareyle sürükleme/boyutlandırmanın bittiği an. Bundan bağımsız gelen çerçeve değişiklikleri
    /// (başlığa çift tıklama, yeşil düğme, uygulamanın "Doldur" menüsü, Stage Manager) kullanıcının
    /// kararıdır: kavga etmek yerine sabitlik bırakılır.
    var sonFareSurukleme: TimeInterval = 0

    private init() {
        duzen = Duzen(rawValue: UserDefaults.standard.string(forKey: "duzen") ?? "") ?? .ikiYari
        surukleAktif = (UserDefaults.standard.object(forKey: "surukleAktif") as? Bool) ?? true
        etkin = (UserDefaults.standard.object(forKey: "etkin") as? Bool) ?? true
        if let kayit = UserDefaults.standard.dictionary(forKey: "olculer") as? [String: [Double]] {
            for (k, d) in kayit where d.count == 3 {
                guard let id = CGDirectDisplayID(k) else { continue }
                olculer[id] = Olcu(ust: d[0], alt: d[1], y: d[2])
            }
        }
    }

    /// Yeni görülen ekran için başlangıç: eski tek-ayar değerleri ya da eşit.
    private var varsayilan: Olcu {
        let d = UserDefaults.standard
        let u = d.object(forKey: "ayrac") as? Double ?? 0.5
        return Olcu(ust: u, alt: d.object(forKey: "ayracAlt") as? Double ?? u, y: d.object(forKey: "ayracY") as? Double ?? 0.5)
    }

    func olcu(_ id: CGDirectDisplayID) -> Olcu { olculer[id] ?? varsayilan }
    func deger(_ c: Cizgi, _ id: CGDirectDisplayID) -> CGFloat { olcu(id)[c] }

    /// Bu çizginin, o ekrandaki pencerelerin öğrenilen en küçük boyutlarına göre gidebileceği aralık.
    /// Çakışırsa sol/üst kazanır (alt sınır üst sınırdan büyük olabilir; o zaman alt sınır uygulanır).
    func sinirlar(_ c: Cizgi, _ id: CGDirectDisplayID) -> (enAz: CGFloat, enCok: CGFloat) {
        guard let ekran = PencereYonetici.ekranBul(id) else { return (0, 1) }
        let v = ekran.visibleFrame.size
        let tam = tamBoyYariVar(id)
        var enAz: CGFloat = 0, enCok: CGFloat = 1
        for b in liste where b.ekranID == id {
            guard let m = b.enKucuk else { continue }
            let s = Geometri.sinir(b.yerlesim, enKucuk: m, cizgi: c, tamBoyYariVar: tam, kullanilabilir: v)
            enAz = max(enAz, s.enAz)
            enCok = min(enCok, s.enCok)
        }
        return (enAz, enCok)
    }

    /// Bir çizgiyi değiştirir, kaydeder ve o ekrandaki sabit pencereleri yeniden dizer.
    /// Değer, küçülmeyen pencerelerin sınırına kırpılır: tutamak o noktada "durur", sonradan geri sekmez.
    func ayarla(_ c: Cizgi, _ id: CGDirectDisplayID, _ deger: CGFloat, neden: String = "kullanıcı") {
        var o = olcu(id)
        let s = sinirlar(c, id)
        let k = Geometri.kirp(deger, enAz: s.enAz, enCok: s.enCok)
        guard abs(o[c] - k) > 0.0005 else { return }
        if neden != "kullanıcı-canlı" {
            pbLog(String(format: "çizgi \(c.rawValue) (ekran %u): %.3f -> %.3f [\(neden)]", id, o[c], k))
        }
        o[c] = k
        olculer[id] = o
        let kayit = Dictionary(uniqueKeysWithValues: olculer.map { (String($0.key), [Double($0.value.ust), Double($0.value.alt), Double($0.value.y)]) })
        UserDefaults.standard.set(kayit, forKey: "olculer")
        yenidenYerlestir(ekranID: id)
    }

    /// Menüdeki kaydırıcılar için: farenin/menünün olduğu ekran.
    var etkinEkranID: CGDirectDisplayID {
        (PencereYonetici.ekran(noktada: NSEvent.mouseLocation) ?? NSScreen.main)?.kimlik ?? 0
    }

    /// Yerleşimin 0...1 oranı (o ekranın güncel orta çizgileriyle).
    func oran(_ y: Yerlesim, _ id: CGDirectDisplayID) -> CGRect {
        Geometri.oran(y, olcu(id), tamBoyYariVar: tamBoyYariVar(id))
    }

    /// Tam boy bir sol/sağ yarı sabitse alt satır da onun çizgisini izler (yoksa üst üste binerler).
    func tamBoyYariVar(_ id: CGDirectDisplayID) -> Bool {
        liste.contains { $0.ekranID == id && ($0.yerlesim == .sol || $0.yerlesim == .sag) }
    }

    /// Bu yerleşimin sütun genişliğini hangi çizgi belirliyor.
    func sutunCizgisi(_ y: Yerlesim, _ id: CGDirectDisplayID) -> Cizgi {
        Geometri.sutunCizgisi(y, tamBoyYariVar: tamBoyYariVar(id))
    }

    func baslat() {
        pbLog("açıldı, erişilebilirlik izni: \(PencereYonetici.izinVarMi())")
        for (i, e) in NSScreen.screens.enumerated() {
            pbLog("ekran \(i)\(i == 0 ? " (ana)" : ""): id \(e.kimlik), çerçeve \(NSStringFromRect(e.frame)), kullanılabilir \(NSStringFromRect(e.visibleFrame))")
        }
        mevcutlariBenimse()
        zamanlayici = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.denetle()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] bildirim in
            guard let app = bildirim.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.liste.removeAll { $0.pid == app.processIdentifier }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.yenidenYerlestir(ekranID: nil)
        }
    }

    /// Açılışta, zaten bir bölmede duran pencereleri yeniden sabitler
    /// (uygulama yeniden başlayınca düzen kaybolmasın).
    func mevcutlariBenimse() {
        guard PencereYonetici.izinVarMi() else { return }
        let adaylar: [Yerlesim] = [.sol, .sag, .ust, .alt, .solUst, .sagUst, .solAlt, .sagAlt,
                                   .solUcte, .ortaUcte, .sagUcte]
        var adaylarListesi: [Bolme] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular
            && app.processIdentifier != getpid() {
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            let pencereler: [AXUIElement] = PencereYonetici.oku(axApp, kAXWindowsAttribute) ?? []
            for w in pencereler where !bolmede(w) && !PencereYonetici.kucultulmus(w) {
                guard let r = PencereYonetici.cerceve(w), let ekran = PencereYonetici.ekran(icin: r) else { continue }
                guard let y = adaylar.first(where: { Self.yakin(r, PencereYonetici.hedef($0, ekran), pay: 8) }) else { continue }
                if adaylarListesi.contains(where: { $0.ekranID == ekran.kimlik && Self.cakisir($0.yerlesim, y) }) { continue }
                adaylarListesi.append(Bolme(pencere: w, pid: app.processIdentifier,
                                            uygulamaAdi: app.localizedName ?? "Pencere",
                                            yerlesim: y, ekranID: ekran.kimlik, kabulEdilen: r))
            }
        }
        // Tek başına duran pencere düzen sayılmaz: bir ekranda en az iki pencere varsa benimse.
        for b in adaylarListesi where adaylarListesi.filter({ $0.ekranID == b.ekranID }).count >= 2 {
            liste.append(b)
            pbLog("açılışta benimsendi: \(b.uygulamaAdi) -> \(b.yerlesim.rawValue)")
        }
    }

    // MARK: Yerleştirme

    /// Sabit pencereleri (bir ekrandakileri ya da hepsini) güncel çizgilere göre hemen yeniden yerleştirir.
    func yenidenYerlestir(ekranID: CGDirectDisplayID?) {
        guard PencereYonetici.izinVarMi() else { return }
        for i in liste.indices where ekranID == nil || liste[i].ekranID == ekranID {
            liste[i].kabulEdilen = nil
            let b = liste[i]
            guard PencereYonetici.gecerliMi(b.pencere), !PencereYonetici.kucultulmus(b.pencere),
                  let ekran = PencereYonetici.ekranBul(b.ekranID) else { continue }  // ekran çıkarıldıysa dokunma; takılınca yeniden dizilir
            PencereYonetici.ayarla(b.pencere, PencereYonetici.hedef(b.yerlesim, ekran))
            liste[i].deneme = 1
        }
        if let ekranID {
            let o = olcu(ekranID)
            pbLog(String(format: "yeniden yerleşim (ekran %u): üst %.3f, alt %.3f, y %.3f", ekranID, o.ust, o.alt, o.y))
        }
    }

    func yerlestir(_ pencere: AXUIElement, _ yerlesim: Yerlesim, _ ekran: NSScreen, animasyonlu: Bool = false) {
        let ekranID = ekran.kimlik

        // Bu pencere zaten bir bölmedeyse oradan çıkar (yer değiştirme için eski yerini hatırla).
        var eski: Bolme?
        if let i = liste.firstIndex(where: { CFEqual($0.pencere, pencere) }) {
            eski = liste.remove(at: i)
        }

        bolerekYerAc(pencere, yerlesim, ekran)

        // Hedef alanla çakışan diğer sabit pencereler.
        let cakisanlar = liste.indices.filter {
            liste[$0].ekranID == ekranID && Self.cakisir(liste[$0].yerlesim, yerlesim)
        }
        if let eski, cakisanlar.count == 1, liste[cakisanlar[0]].yerlesim == yerlesim,
           let eskiEkran = PencereYonetici.ekranBul(eski.ekranID) {
            // Yer değiştir: oradaki pencere bizim eski yerimize geçsin.
            let j = cakisanlar[0]
            liste[j].yerlesim = eski.yerlesim
            liste[j].ekranID = eski.ekranID
            liste[j].kabulEdilen = nil
            liste[j].deneme = 1
            PencereYonetici.ayarla(liste[j].pencere, PencereYonetici.hedef(eski.yerlesim, eskiEkran))
        } else {
            // Çakışanların sabitliği kalkar (pencereleri kapanmaz, sadece serbest kalır).
            for j in cakisanlar.reversed() { liste.remove(at: j) }
        }

        if animasyonlu {
            sessizKadar = ProcessInfo.processInfo.systemUptime + 0.3   // animasyon sırasında koruma araya girmesin
            PencereYonetici.kaydir(pencere, PencereYonetici.hedef(yerlesim, ekran))
        } else {
            PencereYonetici.ayarla(pencere, PencereYonetici.hedef(yerlesim, ekran))
        }

        let pid = PencereYonetici.pid(pencere)
        let ad = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "Pencere"
        liste.append(Bolme(pencere: pencere, pid: pid, uygulamaAdi: ad,
                           yerlesim: yerlesim, ekranID: ekranID, kabulEdilen: nil, deneme: 1))
        pbLog("\(ad) -> \(yerlesim.rawValue)")
    }

    /// Bırakılan yer, bir pencerenin kapladığı yarının/tam ekranın parçasıysa o pencereyi silmek yerine
    /// kalan parçaya çeker (ör. sağ yarıdaki video + sağ alta klasör → video sağ üste geçer).
    /// Sabit pencerelerde ve bir yarıyı neredeyse tam kaplayan sabit olmayan pencerelerde çalışır.
    private func bolerekYerAc(_ pencere: AXUIElement, _ yeni: Yerlesim, _ ekran: NSScreen) {
        var bolundu = false
        for i in liste.indices where liste[i].ekranID == ekran.kimlik && !CFEqual(liste[i].pencere, pencere) {
            guard let kalan = liste[i].yerlesim.bolunce(yeni) else { continue }
            pbLog("\(liste[i].uygulamaAdi): \(liste[i].yerlesim.rawValue) -> \(kalan.rawValue) (yer açıldı)")
            liste[i].yerlesim = kalan
            liste[i].kabulEdilen = nil
            liste[i].deneme = 1
            PencereYonetici.ayarla(liste[i].pencere, PencereYonetici.hedef(kalan, ekran))
            bolundu = true
        }
        guard !bolundu else { return }

        // Sabit değil ama bir yarıyı (veya tam ekranı) kaplayan görünür pencere var mı?
        let yarilar: [Yerlesim] = [.sol, .sag, .ust, .alt, .tam]
        var enIyi: (AXUIElement, NSRunningApplication, Yerlesim, Yerlesim, CGFloat)?
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular
            && app.processIdentifier != getpid() && !app.isHidden {
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            let pencereler: [AXUIElement] = PencereYonetici.oku(axApp, kAXWindowsAttribute) ?? []
            for w in pencereler where !CFEqual(w, pencere) && !bolmede(w) && !PencereYonetici.kucultulmus(w) {
                guard let r = PencereYonetici.cerceve(w) else { continue }
                for y in yarilar {
                    guard let kalan = y.bolunce(yeni) else { continue }
                    let skor = Self.ortusme(r, PencereYonetici.hedef(y, ekran))
                    if skor >= 0.75, skor > (enIyi?.4 ?? 0) { enIyi = (w, app, y, kalan, skor) }
                }
            }
        }
        if let (w, app, y, kalan, _) = enIyi {
            pbLog("\(app.localizedName ?? "?") (sabit değil, \(y.rawValue)) -> \(kalan.rawValue) (yer açıldı)")
            PencereYonetici.ayarla(w, PencereYonetici.hedef(kalan, ekran))
            liste.append(Bolme(pencere: w, pid: app.processIdentifier, uygulamaAdi: app.localizedName ?? "Pencere",
                               yerlesim: kalan, ekranID: ekran.kimlik, kabulEdilen: nil, deneme: 1))
        }
    }

    private static func ortusme(_ a: CGRect, _ b: CGRect) -> CGFloat { Geometri.ortusme(a, b) }

    /// 2 yarı düzeninde: farenin altındaki yarıda başka bir sabit pencere varsa o yarının
    /// üst/alt üçte birinde çeyrek önerilir (iki pencereyi bir yarıya üst üste koymak için).
    func ceyrekOner(_ yari: Yerlesim, ny: CGFloat, ekran: NSScreen, haric: AXUIElement?) -> Yerlesim {
        guard ny < 0.34 || ny > 0.66,
              liste.contains(where: { b in
                  b.ekranID == ekran.kimlik && b.yerlesim == yari && !(haric.map { CFEqual(b.pencere, $0) } ?? false)
              }),
              let c = yari.ceyrek(ust: ny < 0.34) else { return yari }
        return c
    }

    /// İki sabit pencerenin yerini değiştirir.
    func yerDegistir(_ a: Bolme, _ b: Bolme) {
        guard let i = liste.firstIndex(where: { $0.id == a.id }),
              let j = liste.firstIndex(where: { $0.id == b.id }) else { return }
        (liste[i].yerlesim, liste[j].yerlesim) = (liste[j].yerlesim, liste[i].yerlesim)
        (liste[i].ekranID, liste[j].ekranID) = (liste[j].ekranID, liste[i].ekranID)
        for k in [i, j] {
            liste[k].kabulEdilen = nil
            liste[k].deneme = 1
            if let e = PencereYonetici.ekranBul(liste[k].ekranID) {
                PencereYonetici.kaydir(liste[k].pencere, PencereYonetici.hedef(liste[k].yerlesim, e))
            }
        }
        sessizKadar = ProcessInfo.processInfo.systemUptime + 0.3
        pbLog("yer değiştirildi: \(a.uygulamaAdi) <-> \(b.uygulamaAdi)")
    }

    func coz(_ bolme: Bolme) { liste.removeAll { $0.id == bolme.id } }
    func coz(pencere: AXUIElement) { liste.removeAll { CFEqual($0.pencere, pencere) } }
    func hepsiniCoz() { liste.removeAll() }

    func bolmede(_ pencere: AXUIElement) -> Bool { liste.contains { CFEqual($0.pencere, pencere) } }

    // MARK: Koruma döngüsü

    func denetle() {
        guard !liste.isEmpty else { return }
        // Kullanıcı bir şey sürüklerken araya girme; bırakınca karar verilir.
        guard NSEvent.pressedMouseButtons == 0, PencereYonetici.izinVarMi() else { return }
        guard etkin, ProcessInfo.processInfo.systemUptime >= sessizKadar else { return }
        // Önce: biri sabit pencereyi iç kenarından boyutlandırdı mı? Öyleyse geri itme, çizgiyi taşı.
        if icKenarCekildi() { return }

        var silinecek: [UUID] = []
        var reddeden = false
        for i in liste.indices {
            let b = liste[i]
            guard PencereYonetici.gecerliMi(b.pencere) else { silinecek.append(b.id); continue }
            guard !PencereYonetici.kucultulmus(b.pencere),
                  let simdi = PencereYonetici.cerceve(b.pencere) else { continue }
            guard let ekran = PencereYonetici.ekranBul(b.ekranID) else { continue }  // ekran çıkarıldıysa dokunma; takılınca yeniden dizilir
            let hedef = PencereYonetici.hedef(b.yerlesim, ekran)
            if Self.yakin(simdi, hedef) { liste[i].deneme = 0; continue }
            if let kabul = b.kabulEdilen, Self.yakin(simdi, kabul) { continue }
            if b.deneme == 1 {
                // Belki uygulama geç kaldı: bir kez daha dene.
                PencereYonetici.ayarla(b.pencere, hedef)
                liste[i].deneme = 2
                continue
            }
            if b.deneme >= 2 {
                // İki denemede de oturmadı: uygulama bu boyutu reddediyor (minimum boyut vb.). Kabul et.
                liste[i].kabulEdilen = simdi
                liste[i].deneme = 0
                if simdi.width > hedef.width + 4 || simdi.height > hedef.height + 4 {
                    let w = simdi.width > hedef.width + 4 ? simdi.width : 0
                    let h = simdi.height > hedef.height + 4 ? simdi.height : 0
                    liste[i].enKucuk = CGSize(width: max(w, b.enKucuk?.width ?? 0),
                                              height: max(h, b.enKucuk?.height ?? 0))
                }
                reddeden = true
                pbLog("\(b.uygulamaAdi) hedefi reddetti: \(Int(simdi.width))x\(Int(simdi.height)) (hedef \(Int(hedef.width))x\(Int(hedef.height)))")
                continue
            }
            // Fareyle sürüklenip bölme dışına bırakıldıysa geri koy. Fare olmadan değiştiyse
            // (çift tıklama ile büyütme, yeşil düğme, "Doldur" menüsü...) kullanıcının kararıdır: bırak.
            if ProcessInfo.processInfo.systemUptime - sonFareSurukleme > 1.0 {
                pbLog("\(b.uygulamaAdi) fare sürüklemesi olmadan değişti (büyütme/doldurma): sabitlik kaldırıldı")
                silinecek.append(b.id)
                continue
            }
            PencereYonetici.ayarla(b.pencere, hedef)
            liste[i].deneme = 1
        }
        if !silinecek.isEmpty { liste.removeAll { silinecek.contains($0.id) } }
        if reddeden { minimumuUyarla() }
    }

    /// Sabit bir pencerenin sadece iç kenarı (orta çizgiye bakan) oynadıysa yeni orta çizgiyi uygular.
    /// Fare isabet testine güvenmez: kenar tutulurken farenin altındaki pencere komşu olabilir.
    private func icKenarCekildi() -> Bool {
        // İç kenar ancak fareyle çekilir; yakın zamanda fare sürüklemesi yoksa uygulamanın kendi
        // gecikmeli boyut değişikliğini çizgi hareketi sanma.
        guard ProcessInfo.processInfo.systemUptime - sonFareSurukleme < 1.0 else { return false }
        for b in liste where b.deneme == 0 {
            guard let r = PencereYonetici.cerceve(b.pencere),
                  let ekran = PencereYonetici.ekranBul(b.ekranID) else { continue }
            let e = b.kabulEdilen ?? PencereYonetici.hedef(b.yerlesim, ekran)
            guard let (dikey, kenar) = Geometri.icKenar(b.yerlesim, gercek: r, beklenen: e) else { continue }
            let v = PencereYonetici.cevir(ekran.visibleFrame)
            let c: Cizgi = dikey ? sutunCizgisi(b.yerlesim, b.ekranID) : .y
            let yeni = Self.sinirla(dikey ? (kenar - v.minX) / v.width : (kenar - v.minY) / v.height)
            if abs(yeni - deger(c, b.ekranID)) > 0.005 {
                pbLog("\(b.uygulamaAdi) iç kenardan çekildi")
                ayarla(c, b.ekranID, yeni, neden: "iç kenar")
                return true
            }
        }
        return false
    }

    /// Bazı uygulamalar kendi minimum boyutunun altına inmez. Öyle bir pencere varsa orta çizgiyi
    /// onun gerçek boyutuna kaydırır; aynı ekrandaki tüm sabit pencereler yeni çizgiye göre dizilir.
    /// İki taraf da direnirse sol/üst kazanır; sağ/alttaki olabildiğince küçük kalıp kenara yaslanır.
    private func minimumuUyarla() {
        guard !uyarlaniyor else { return }
        uyarlaniyor = true
        defer { uyarlaniyor = false }

        // Öğrenilen en küçük boyutlar çizgileri sınırlar; ayarla() kırpar.
        let ekranlar = Set(liste.filter { $0.enKucuk != nil }.map(\.ekranID))
        for id in ekranlar {
            for c in Cizgi.allCases { ayarla(c, id, deger(c, id), neden: "en küçük boyut") }
        }
        kenaraYasla()
    }

    /// Hâlâ hedefinden büyük kalan sağ/alt pencereleri ekran kenarına yaslar (taşmasın).
    private func kenaraYasla() {
        for i in liste.indices {
            let b = liste[i]
            guard b.yerlesim.sagTaraf || b.yerlesim.altTaraf,
                  let r = PencereYonetici.cerceve(b.pencere),
                  let ekran = PencereYonetici.ekranBul(b.ekranID) else { continue }
            let h = PencereYonetici.hedef(b.yerlesim, ekran)
            let v = PencereYonetici.cevir(ekran.visibleFrame)
            var x = r.minX, y = r.minY
            if b.yerlesim.sagTaraf, r.width > h.width + 4 { x = v.maxX - r.width }
            if b.yerlesim.altTaraf, r.height > h.height + 4 { y = v.maxY - r.height }
            guard x != r.minX || y != r.minY else { continue }
            let yaslanmis = CGRect(x: x, y: y, width: r.width, height: r.height)
            PencereYonetici.ayarla(b.pencere, yaslanmis)
            liste[i].kabulEdilen = yaslanmis
            liste[i].deneme = 0
        }
    }

    private static func yakin(_ a: CGRect, _ b: CGRect, pay: CGFloat = 2) -> Bool { Geometri.yakin(a, b, pay: pay) }

    private static func cakisir(_ a: Yerlesim, _ b: Yerlesim) -> Bool { Geometri.cakisir(a, b) }
}
