import SwiftUI

// Liquid Glass (macOS 26) varsa onu kullan, yoksa eski cam (material) görünümüne düş.
// Xcode 26 / Swift 6.2 ile derlenince gerçek `glassEffect` devreye girer.

extension View {
    @ViewBuilder
    func camEtkisi(kose: CGFloat, renk: Color? = nil, etkilesimli: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffect(camTuru(renk: renk, etkilesimli: etkilesimli),
                             in: RoundedRectangle(cornerRadius: kose, style: .continuous))
        } else {
            self.eskiCam(kose: kose, renk: renk)
        }
        #else
        self.eskiCam(kose: kose, renk: renk)
        #endif
    }

    func eskiCam(kose: CGFloat, renk: Color?) -> some View {
        let sekil = RoundedRectangle(cornerRadius: kose, style: .continuous)
        return self.background {
            ZStack {
                sekil.fill(.ultraThinMaterial)
                if let renk { sekil.fill(renk.opacity(0.25)) }
                sekil.strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            }
        }
    }
}

#if compiler(>=6.2)
@available(macOS 26.0, *)
func camTuru(renk: Color?, etkilesimli: Bool) -> Glass {
    var cam = Glass.regular
    if let renk { cam = cam.tint(renk.opacity(0.35)) }
    if etkilesimli { cam = cam.interactive() }
    return cam
}
#endif

/// Yakın cam parçalarının birbirine akışkan şekilde kaynaşması için kapsayıcı.
struct CamKap<Icerik: View>: View {
    var aralik: CGFloat = 12
    @ViewBuilder var icerik: () -> Icerik

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: aralik) { icerik() }
        } else {
            icerik()
        }
        #else
        icerik()
        #endif
    }
}
