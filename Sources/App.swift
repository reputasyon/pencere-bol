import SwiftUI
import ServiceManagement

@main
struct PencereBolApp: App {
    @NSApplicationDelegateAdaptor(UygulamaDelegesi.self) private var delege
    @StateObject private var bolmeler = Bolmeler.shared

    var body: some Scene {
        MenuBarExtra {
            AnaPanel().environmentObject(bolmeler)
        } label: {
            Image(systemName: bolmeler.etkin ? "rectangle.split.2x2" : "rectangle.dashed")
        }
        .menuBarExtraStyle(.window)
    }
}

final class UygulamaDelegesi: NSObject, NSApplicationDelegate {
    private var onizlemePenceresi: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--onizleme") { onizlemeAc(); return }
        _ = PencereYonetici.shared
        girisOgesiniTazele()
        Kisayollar.kur()
        Bolmeler.shared.baslat()
        Surukleme.shared.baslat()
        Dikisler.shared.baslat()
        PencereYonetici.izinVarMi(sor: true)
    }
}

extension UygulamaDelegesi {
    /// Geliştirme: paneli normal bir pencerede açar (ekran görüntüsü almak için). Pencere taşımaz,
    /// kısayol/izleyici kurmaz; sadece mevcut düzeni okur.
    func onizlemeAc() {
        Bolmeler.shared.mevcutlariBenimse()
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 368, height: 700),
                         styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = false
        w.backgroundColor = .clear
        let gorunum = AnaPanel().environmentObject(Bolmeler.shared)
            .background(VisualEffect())
        w.contentView = NSHostingView(rootView: gorunum)
        w.setContentSize(w.contentView!.fittingSize)
        w.center()
        w.orderFrontRegardless()
        onizlemePenceresi = w
        pbLog("önizleme penceresi: \(w.windowNumber)")
    }
}

private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

extension UygulamaDelegesi {
    /// "Açılışta başlat" açıksa giriş öğesini şu an çalışan kopyaya (/Applications) bağlar.
    /// Eskiden harici SSD'deki build yoluna kayıtlıydı; girişte disk takılı değilse açılmıyordu.
    func girisOgesiniTazele() {
        let yol = Bundle.main.bundlePath
        pbLog("çalışan kopya: \(yol)")
        guard yol.hasPrefix("/Applications/"), SMAppService.mainApp.status == .enabled else { return }
        do {
            try SMAppService.mainApp.unregister()
            try SMAppService.mainApp.register()
            pbLog("giriş öğesi bu kopyaya bağlandı")
        } catch {
            pbLog("giriş öğesi tazelenemedi: \(error.localizedDescription)")
        }
    }
}

// MARK: - Ana panel

struct AnaPanel: View {
    @EnvironmentObject var bolmeler: Bolmeler
    @State private var izin = PencereYonetici.izinVarMi()
    @State private var acilistaBaslat = SMAppService.mainApp.status == .enabled
    @State private var ekranID: CGDirectDisplayID = Bolmeler.shared.etkinEkranID
    @AppStorage("tanitimGoruldu") private var tanitimGoruldu = false
    /// Seçili ekranda gerçekte açık olan, sabit olmayan pencereler.
    @State private var serbestler: [SerbestPencere] = []

    private var ekran: NSScreen? { PencereYonetici.ekranBul(ekranID) ?? NSScreen.screens.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            baslik
            if !izin { IzinKarti(izin: $izin) }
            if !tanitimGoruldu { TanitimKarti { withAnimation(.spring(response: 0.3)) { tanitimGoruldu = true } } }

            VStack(spacing: 10) {
                if NSScreen.screens.count > 1 { ekranSecici }
                if let ekran {
                    MiniHarita(ekran: ekran, serbestler: serbestler)
                        .opacity(bolmeler.etkin ? 1 : 0.45)
                        .allowsHitTesting(bolmeler.etkin)
                }
                DuzenSecici()
            }
            .padding(12)
            .camEtkisi(kose: 16)

            KisayolListesi()
            Divider().opacity(0.5)
            altSatir
        }
        .padding(14)
        .frame(width: 340)
        .onAppear {
            izin = PencereYonetici.izinVarMi()
            // Farenin olduğu ekran; orada sabit pencere yoksa ama başka ekranda varsa onu göster.
            let fareninki = bolmeler.etkinEkranID
            if bolmeler.liste.contains(where: { $0.ekranID == fareninki }) || bolmeler.liste.isEmpty {
                ekranID = fareninki
            } else if let ilk = bolmeler.liste.first {
                ekranID = ilk.ekranID
            }
            // Önizleme modu: --ekran <id>
            if let i = CommandLine.arguments.firstIndex(of: "--ekran"), i + 1 < CommandLine.arguments.count,
               let id = CGDirectDisplayID(CommandLine.arguments[i + 1]) { ekranID = id }
        }
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in
            let simdi = PencereYonetici.izinVarMi()
            if simdi != izin { withAnimation { izin = simdi } }
        }
        .onAppear { serbestleriOku() }
        .onChange(of: ekranID) { _, _ in serbestleriOku() }
        .onChange(of: bolmeler.liste.map(\.id)) { _, _ in serbestleriOku() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in serbestleriOku() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
            serbestleriOku()
        }
    }

    private func serbestleriOku() {
        guard let ekran else { return }
        let yeni = SerbestPencere.oku(ekran)
        if yeni != serbestler { withAnimation(.easeOut(duration: 0.2)) { serbestler = yeni } }
    }

    /// Seçili monitör için: "DELL U2723 · 1 pencere, tam ekran" / "Studio Display · 4 pencere sabit".
    private var durumMetni: String {
        guard bolmeler.etkin else { return "Kapalı" }
        let ad = ekran?.localizedName ?? "Ekran"
        let sabit = bolmeler.liste.filter { $0.ekranID == ekranID }.count
        let serbest = serbestler.count
        if sabit == 0 && serbest == 0 { return "\(ad) · boş" }
        var parcalar: [String] = []
        if sabit > 0 { parcalar.append("\(sabit) pencere sabit") }
        if serbest > 0 {
            let tam = serbestler.contains { $0.tamEkran }
            parcalar.append(sabit > 0 ? "\(serbest) serbest" : "\(serbest) pencere" + (tam ? ", tam ekran" : ""))
        }
        return "\(ad) · " + parcalar.joined(separator: ", ")
    }

    private var baslik: some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.split.2x2.fill")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.accentColor)
                .font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text("PencereBöl").font(.headline)
                Text(durumMetni)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .animation(.default, value: durumMetni)
            }
            Spacer()
            Toggle("", isOn: $bolmeler.etkin)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
    }

    private var ekranSecici: some View {
        Picker("Ekran", selection: $ekranID) {
            ForEach(NSScreen.screens, id: \.kimlik) { e in
                Text(e.localizedName).tag(e.kimlik)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
    }

    private var altSatir: some View {
        HStack(spacing: 10) {
            Toggle("Açılışta başlat", isOn: $acilistaBaslat)
                .toggleStyle(.checkbox)
                .onChange(of: acilistaBaslat) { _, acik in
                    do {
                        if acik { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                    } catch {
                        acilistaBaslat = SMAppService.mainApp.status == .enabled
                    }
                }
            Spacer()
            Menu {
                Toggle("Sürükle-bırak", isOn: $bolmeler.surukleAktif)
                Text("⌥ basılı bırakırsan pencere serbest kalır")
                Divider()
                if !bolmeler.liste.isEmpty {
                    Button("Tüm sabitlemeleri kaldır") { bolmeler.hepsiniCoz() }
                }
                Button("PencereBöl Hakkında") {
                    NSApp.activate()
                    NSApp.orderFrontStandardAboutPanel(nil)
                }
            } label: {
                Image(systemName: "gearshape").symbolRenderingMode(.hierarchical)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Button("Çık") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
        }
        .font(.callout)
    }
}

// MARK: - Mini harita

/// Ekranın canlı küçük haritası: bölmeler, içlerindeki uygulamalar, sürüklenebilir çizgiler.
struct MiniHarita: View {
    @EnvironmentObject var bolmeler: Bolmeler
    let ekran: NSScreen
    /// Ekrandaki sabit olmayan pencereler (gerçekte ne açık, onu göstermek için).
    let serbestler: [SerbestPencere]
    @State private var ustunde = false

    private var id: CGDirectDisplayID { ekran.kimlik }
    private let genislik: CGFloat = 288

    /// Düzen kılavuzları: ekranda sabit pencere varsa ya da fare haritanın üstündeyse.
    private var kilavuz: Bool { ustunde || bolmeler.liste.contains { $0.ekranID == id } }

    /// Gösterilecek yerler: sabit pencereler + (kılavuz açıksa) düzenin onlarla çakışmayan boş bölmeleri.
    private var yerler: [(Yerlesim, Bolme?)] {
        let sabitler = bolmeler.liste.filter { $0.ekranID == id }
        var l: [(Yerlesim, Bolme?)] = sabitler.map { ($0.yerlesim, $0) }
        guard kilavuz else { return l }
        for y in bolmeler.duzen.bolmeler {
            let o = bolmeler.oran(y, id)
            let cakisiyor = sabitler.contains {
                let k = bolmeler.oran($0.yerlesim, id).intersection(o)
                return !k.isNull && k.width * k.height > 0.01
            }
            if !cakisiyor { l.append((y, nil)) }
        }
        return l
    }

    var body: some View {
        let v = ekran.visibleFrame
        let yukseklik = genislik * v.height / v.width
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.18))
            // Önce gerçekte açık olan serbest pencereler (büyükten küçüğe), üstünde bölmeler.
            ForEach(serbestler) { p in
                SerbestKutu(pencere: p)
                    .frame(width: max(p.oran.width * genislik - 4, 0), height: max(p.oran.height * yukseklik - 4, 0))
                    .offset(x: p.oran.minX * genislik + 2, y: p.oran.minY * yukseklik + 2)
            }
            ForEach(yerler, id: \.0) { y, b in
                let o = bolmeler.oran(y, id)
                HaritaBolmesi(yerlesim: y, bolme: b, ekran: ekran,
                              altindaPencereVar: b == nil && serbestler.contains { Self.kaplar($0.oran, o) })
                    .frame(width: max(o.width * genislik - 4, 0), height: max(o.height * yukseklik - 4, 0))
                    .offset(x: o.minX * genislik + 2, y: o.minY * yukseklik + 2)
                    .transition(.opacity)
            }
            if kilavuz { dikisler(yukseklik).transition(.opacity) }
            if let tam = serbestler.first(where: \.tamEkran), !bolmeler.liste.contains(where: { $0.ekranID == id }) {
                Text("Tam ekran: \(tam.ad)")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.regularMaterial, in: Capsule())
                    .frame(width: genislik, height: yukseklik, alignment: .bottom)
                    .padding(.bottom, 6)
                    .allowsHitTesting(false)
                    .opacity(ustunde ? 0 : 1)
            }
        }
        .frame(width: genislik, height: yukseklik)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { ustunde = h } }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: bolmeler.olcu(id))
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: bolmeler.liste.map(\.yerlesim))
    }

    /// Pencere, bölmenin büyük kısmını kaplıyor mu?
    static func kaplar(_ p: CGRect, _ b: CGRect) -> Bool {
        let k = p.intersection(b)
        return !k.isNull && (k.width * k.height) / max(b.width * b.height, 0.0001) > 0.6
    }

    @ViewBuilder
    private func dikisler(_ h: CGFloat) -> some View {
        let o = bolmeler.olcu(id)
        switch bolmeler.duzen {
        case .ikiYari:
            HaritaDikisi(dikey: true, cizgi: .ust, ekranID: id, uzunluk: h, boyut: genislik)
                .offset(x: o.ust * genislik - 6, y: 0)
        case .dortCeyrek:
            let altCizgi: Bolmeler.Cizgi = bolmeler.tamBoyYariVar(id) ? .ust : .alt
            HaritaDikisi(dikey: true, cizgi: .ust, ekranID: id, uzunluk: o.y * h, boyut: genislik)
                .offset(x: o.ust * genislik - 6, y: 0)
            HaritaDikisi(dikey: true, cizgi: altCizgi, ekranID: id, uzunluk: (1 - o.y) * h, boyut: genislik)
                .offset(x: o[altCizgi] * genislik - 6, y: o.y * h)
            HaritaDikisi(dikey: false, cizgi: .y, ekranID: id, uzunluk: genislik, boyut: h)
                .offset(x: 0, y: o.y * h - 6)
        case .ucSutun:
            EmptyView()
        }
    }
}

/// Haritada bir bölme: doluysa uygulama simgesi + adı, boşsa kesikli "Boş".
struct HaritaBolmesi: View {
    @EnvironmentObject var bolmeler: Bolmeler
    let yerlesim: Yerlesim
    let bolme: Bolme?
    let ekran: NSScreen
    var altindaPencereVar = false
    @State private var ustunde = false

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if let bolme {
                sekil.fill(Color.accentColor.opacity(ustunde ? 0.30 : 0.20))
                sekil.strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
                VStack(spacing: 3) {
                    Image(nsImage: NSRunningApplication(processIdentifier: bolme.pid)?.icon ?? NSImage())
                        .resizable().frame(width: 28, height: 28)
                    Text(bolme.uygulamaAdi).font(.caption2.weight(.medium)).lineLimit(1)
                        .padding(.horizontal, 4)
                }
                if ustunde {
                    HStack(spacing: 4) {
                        if tekBasina {
                            kucukDugme("arrow.up.left.and.arrow.down.right", "Ekranı kapla") { tamEkran(bolme) }
                        }
                        kucukDugme("pin.slash.fill", "Sabitlemeyi kaldır") { withAnimation { bolmeler.coz(bolme) } }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(3)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            } else {
                sekil.fill(Color.white.opacity(ustunde ? 0.10 : (altindaPencereVar ? 0 : 0.04)))
                sekil.strokeBorder(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                if ustunde {
                    sekil.strokeBorder(Color.accentColor, lineWidth: 1.5)
                    Text(yerlesim.kisaAd)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.regularMaterial, in: Capsule())
                } else if !altindaPencereVar {
                    Text("Boş").font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
        .contentShape(sekil)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { ustunde = h } }
        .onTapGesture(count: 2) { if let bolme { tamEkran(bolme) } }
        .onTapGesture { if bolme == nil { PencereYonetici.shared.ondekiniYerlestir(yerlesim, ekran) } }
        .help(bolme == nil ? "Bu ekrandaki öndeki pencereyi buraya koy" : "\(yerlesim.baslik) · çift tık: ekranı kapla")
        .contextMenu {
            if let bolme {
                let digerleri = bolmeler.liste.filter { $0.ekranID == bolme.ekranID && $0.id != bolme.id }
                ForEach(digerleri) { d in
                    Button("\(d.uygulamaAdi) ile yer değiştir") { bolmeler.yerDegistir(bolme, d) }
                }
                if !digerleri.isEmpty { Divider() }
                Button("Ekranı kapla") { tamEkran(bolme) }
                Button("Sabitlemeyi kaldır") { bolmeler.coz(bolme) }
            } else {
                Button("Öndeki pencereyi buraya koy") {
                    PencereYonetici.shared.ondekiniYerlestir(yerlesim, ekran)
                }
            }
        }
    }
}

extension HaritaBolmesi {
    /// "Ekranı kapla": pencere kullanılabilir alanın tamamını kaplar (macOS'un "Doldur"u gibi, ayrı Space
    /// açan tam ekran değil) ve sabitliği kalkar — başlığa çift tıklamayla aynı kural.
    func tamEkran(_ b: Bolme) {
        guard let e = PencereYonetici.ekranBul(b.ekranID) else { return }
        Bolmeler.shared.coz(b)
        PencereYonetici.kaydir(b.pencere, PencereYonetici.cevir(e.visibleFrame))
        pbLog("\(b.uygulamaAdi) ekranı kapladı (sabitlik kaldırıldı)")
    }

    /// Bu ekranda başka sabit pencere yok mu (tek başına mı)?
    var tekBasina: Bool {
        guard let bolme else { return false }
        return !bolmeler.liste.contains { $0.ekranID == bolme.ekranID && $0.id != bolme.id }
    }

    func kucukDugme(_ simge: String, _ ipucu: String, _ eylem: @escaping () -> Void) -> some View {
        Button(action: eylem) { Image(systemName: simge).font(.caption2) }
            .buttonStyle(.borderless)
            .padding(4)
            .background(.regularMaterial, in: Circle())
            .help(ipucu)
    }
}

/// Haritadaki sürüklenebilir çizgi (ekrandaki dikişle aynı çizgiyi oynatır).
struct HaritaDikisi: View {
    @EnvironmentObject var bolmeler: Bolmeler
    let dikey: Bool
    let cizgi: Bolmeler.Cizgi
    let ekranID: CGDirectDisplayID
    /// Dikişin uzunluğu ve dik eksendeki harita boyutu (oran hesabı için).
    let uzunluk: CGFloat
    let boyut: CGFloat
    @State private var ustunde = false
    @State private var surukleniyor = false
    @State private var baslangic: CGFloat = 0

    var body: some View {
        let etkin = ustunde || surukleniyor
        ZStack {
            Color.clear
            Capsule()
                .fill(surukleniyor ? Color.accentColor : Color.white.opacity(etkin ? 0.9 : 0.5))
                .frame(width: dikey ? 3 : min(28, uzunluk * 0.4), height: dikey ? min(28, uzunluk * 0.4) : 3)
                .shadow(color: .black.opacity(0.3), radius: 1)
        }
        .frame(width: dikey ? 12 : uzunluk, height: dikey ? uzunluk : 12)
        .contentShape(Rectangle())
        .onHover { h in
            ustunde = h
            if h { (dikey ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push() } else { NSCursor.pop() }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .local)
                .onChanged { g in
                    if !surukleniyor {
                        surukleniyor = true
                        baslangic = bolmeler.deger(cizgi, ekranID)
                    }
                    let fark = (dikey ? g.translation.width : g.translation.height) / boyut
                    bolmeler.ayarla(cizgi, ekranID, baslangic + fark, neden: "kullanıcı-canlı")
                }
                .onEnded { g in
                    let fark = (dikey ? g.translation.width : g.translation.height) / boyut
                    bolmeler.ayarla(cizgi, ekranID, baslangic + fark, neden: "kullanıcı (harita)")
                    surukleniyor = false
                }
        )
        .animation(.easeOut(duration: 0.12), value: etkin)
    }
}

/// Haritada gösterilen, sabit olmayan gerçek pencere.
struct SerbestPencere: Identifiable, Equatable {
    let id: String
    let oran: CGRect
    let pid: pid_t
    let ad: String
    /// Ekranın (neredeyse) tamamını kaplıyor: büyütülmüş ya da tam ekran.
    var tamEkran: Bool { oran.width >= 0.95 && oran.height >= 0.95 }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.oran == b.oran }

    /// O ekranda görünen, sabit olmayan standart pencereler; arkadan öne sıralı.
    static func oku(_ ekran: NSScreen) -> [SerbestPencere] {
        guard PencereYonetici.izinVarMi() else { return [] }
        let v = PencereYonetici.cevir(ekran.visibleFrame)
        // Pencere sunucusunun önden arkaya sırası: haritada gerçek üst üste binme sırasıyla çizmek için.
        let sira: [(pid_t, CGRect)] = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                                  kCGNullWindowID) as? [[String: Any]] ?? [])
            .compactMap { w in
                guard (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                      let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                      let d = w[kCGWindowBounds as String] as? NSDictionary,
                      let r = CGRect(dictionaryRepresentation: d as CFDictionary) else { return nil }
                return (pid, r)
            }
        var l: [(SerbestPencere, Int)] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular
            && !app.isHidden && app.processIdentifier != getpid() {
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            let pencereler: [AXUIElement] = PencereYonetici.oku(axApp, kAXWindowsAttribute) ?? []
            for (i, w) in pencereler.enumerated() {
                guard !Bolmeler.shared.bolmede(w), !PencereYonetici.kucultulmus(w),
                      (PencereYonetici.oku(w, kAXSubroleAttribute) as String?) == kAXStandardWindowSubrole,
                      let r = PencereYonetici.cerceve(w), r.width > 120, r.height > 80,
                      PencereYonetici.ekran(icin: r)?.kimlik == ekran.kimlik else { continue }
                let k = r.intersection(v)
                guard !k.isNull else { continue }
                // Ekranda görünmüyorsa (başka Space vb.) gösterme.
                guard let z = sira.firstIndex(where: { $0.0 == app.processIdentifier && Geometri.yakin($0.1, r, pay: 3) })
                else { continue }
                let o = CGRect(x: (k.minX - v.minX) / v.width, y: (k.minY - v.minY) / v.height,
                               width: k.width / v.width, height: k.height / v.height)
                l.append((SerbestPencere(id: "\(app.processIdentifier)-\(i)", oran: o, pid: app.processIdentifier,
                                         ad: app.localizedName ?? "Pencere"), z))
            }
        }
        // Arkadan öne: öndeki pencere en son çizilir, arkadakini örter (gerçekteki gibi).
        return l.sorted { $0.1 > $1.1 }.map(\.0)
    }
}

/// Haritada serbest pencere: küçük bir pencere gibi çizilir — üstte simge + ad şeridi, dolgu arkadakini örter.
/// Böylece üst üste binen pencereler de okunur kalır.
struct SerbestKutu: View {
    let pencere: SerbestPencere

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: 6, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Image(nsImage: NSRunningApplication(processIdentifier: pencere.pid)?.icon ?? NSImage())
                    .resizable().frame(width: 14, height: 14)
                Text(pencere.ad).font(.system(size: 9, weight: .medium)).lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.07))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(sekil.fill(Color(nsColor: .windowBackgroundColor)).overlay(sekil.fill(Color.primary.opacity(0.06))))
        .overlay(sekil.strokeBorder(Color.primary.opacity(0.28), lineWidth: 0.75))
        .clipShape(sekil)
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .allowsHitTesting(false)
        .help("\(pencere.ad) (sabit değil)")
    }
}

// MARK: - Düzen seçici

struct DuzenSecici: View {
    @EnvironmentObject var bolmeler: Bolmeler

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Duzen.allCases) { d in
                let secili = bolmeler.duzen == d
                Button {
                    withAnimation(.spring(response: 0.3)) { bolmeler.duzen = d }
                } label: {
                    VStack(spacing: 5) {
                        DuzenSimgesi(duzen: d, secili: secili).frame(width: 34, height: 22)
                        Text(d.baslik).font(.caption2.weight(secili ? .semibold : .regular))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(secili ? .primary : .secondary)
                .camEtkisi(kose: 10, renk: secili ? .accentColor : nil, etkilesimli: true)
            }
        }
    }
}

/// Düzeni küçük dikdörtgenlerle çizen simge.
struct DuzenSimgesi: View {
    let duzen: Duzen
    let secili: Bool

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                ForEach(duzen.bolmeler) { y in
                    let o = y.oran
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(secili ? Color.accentColor : Color.secondary.opacity(0.55))
                        .frame(width: max(o.width * g.size.width - 2, 0), height: max(o.height * g.size.height - 2, 0))
                        .offset(x: o.minX * g.size.width + 1, y: o.minY * g.size.height + 1)
                }
            }
        }
    }
}

// MARK: - Kartlar

struct IzinKarti: View {
    @Binding var izin: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Erişilebilirlik izni gerekli").font(.callout.weight(.semibold))
                Text("Pencereleri taşıyabilmek için").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("İzin ver") {
                izin = PencereYonetici.izinVarMi(sor: true)
                PencereYonetici.izinAyarlariniAc()
            }
            .controlSize(.small)
        }
        .padding(12)
        .camEtkisi(kose: 16)
    }
}

struct TanitimKarti: View {
    let kapat: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                adim("hand.draw", "Başlığından\nsürükle")
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                adim("rectangle.split.2x2", "Bir bölmeye\nbırak")
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                adim("pin", "Orada\nsabit kalır")
            }
            HStack {
                Text("Kapanınca sadece o bölme boşalır.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Anladım", action: kapat).controlSize(.small)
            }
        }
        .padding(12)
        .camEtkisi(kose: 16)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func adim(_ simge: String, _ metin: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: simge)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.accentColor)
                .font(.title3)
            Text(metin).font(.caption2).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct KisayolListesi: View {
    @State private var acik = false
    private let satirlar: [(String, String)] = [
        ("← →", "Sol / sağ yarı"),
        ("↑ ↓", "Üst / alt yarı"),
        ("U I J K", "Çeyrekler"),
        ("D F G", "Üçte birler"),
        ("↩", "Tam ekran"),
        ("C", "Ortala"),
        ("⌫", "Serbest bırak"),
    ]

    var body: some View {
        DisclosureGroup(isExpanded: $acik) {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                ForEach(satirlar, id: \.0) { tus, ne in
                    GridRow {
                        HStack(spacing: 3) {
                            Tus("⌃"); Tus("⌥"); Tus(tus)
                        }
                        Text(ne).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            Label("Kısayollar", systemImage: "keyboard")
                .symbolRenderingMode(.hierarchical)
                .font(.callout)
        }
    }
}

struct Tus: View {
    let metin: String
    init(_ metin: String) { self.metin = metin }

    var body: some View {
        Text(metin)
            .font(.caption2.weight(.medium).monospaced())
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
            )
    }
}
