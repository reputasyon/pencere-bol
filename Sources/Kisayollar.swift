import AppKit
import Carbon.HIToolbox

/// Genel klavye kısayolları (Carbon hot key; ek izin gerektirmez).
/// ⌃⌥ + ok/harf → yerleştir ve sabitle, ⌃⌥⌫ → odaktaki pencereyi serbest bırak.
enum Kisayollar {
    private static var kayitlar: [EventHotKeyRef?] = []
    private static let serbestID: UInt32 = 900

    static func kur() {
        var tur = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, olay, _ in
            var kimlik = EventHotKeyID()
            GetEventParameter(olay, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &kimlik)
            let no = Int(kimlik.id)
            DispatchQueue.main.async {
                if kimlik.id == Kisayollar.serbestID {
                    PencereYonetici.shared.odakliyiSerbestBirak()
                } else if no < Yerlesim.allCases.count {
                    PencereYonetici.shared.kisayolla(Yerlesim.allCases[no])
                }
            }
            return noErr
        }, 1, &tur, nil, nil)

        let ozel = UInt32(controlKey | optionKey)
        for (i, y) in Yerlesim.allCases.enumerated() {
            kaydet(tus: y.tus, ozel: ozel, id: UInt32(i))
        }
        kaydet(tus: kVK_Delete, ozel: ozel, id: serbestID)
    }

    private static func kaydet(tus: Int, ozel: UInt32, id: UInt32) {
        var ref: EventHotKeyRef?
        let kimlik = EventHotKeyID(signature: OSType(0x50424C31), id: id) // "PBL1"
        RegisterEventHotKey(UInt32(tus), ozel, kimlik, GetApplicationEventTarget(), 0, &ref)
        kayitlar.append(ref)
    }
}
