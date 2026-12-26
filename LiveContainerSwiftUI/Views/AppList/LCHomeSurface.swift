// An independent background keeps app artwork, hit testing, drag previews
// and text out of the optical pass. The glass choice also works on iOS 15–18.
import SwiftUI

enum LCHomeSurfaceRole { case indicator, dock, folder, field }

struct LCHomeSurface<S: InsettableShape>: View {
    let style: LCHomeLauncherStyle
    let role: LCHomeSurfaceRole
    let shape: S
    var darkInk = false
    var lean: CGFloat = 0

    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    private var light: Bool { role == .field ? scheme == .light : darkInk }
    private var stronger: Bool { contrast == .increased }

    var body: some View {
        Group {
            if opaque {
                shape.fill(Color(white: light ? 0.88 : 0.17))
            } else if role == .folder {
                if #available(iOS 26.0, *), style == .glass { glass } else { classic }
            } else if style == .glass && (role == .dock || role == .indicator) {
                LCHomeLens(shape: shape, dock: role == .dock, darkInk: darkInk, contrast: stronger, lean: lean)
            } else if style == .glass {
                glass
            } else {
                classic
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var classic: some View {
        switch role {
        case .indicator:
            // As on the reference, use a soft neutral shade even on cream.
            shape.fill(.ultraThinMaterial)
                .environment(\.colorScheme, darkInk ? .light : .dark)
                .opacity(0.45)
                .background(shape.fill(Color.black.opacity(darkInk ? 0.26 : 0.16)))
        case .dock:
            shape.fill(.ultraThinMaterial).background(shape.fill(Color.black.opacity(0.10)))
        case .folder:
            shape.fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                .overlay(shape.fill(Color(white: 0.10).opacity(0.17)))
        case .field:
            shape.fill(.regularMaterial)
        }
    }

    @ViewBuilder private var glass: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(role == .folder ? .clear : .regular, in: shape)
                .environment(\.colorScheme, light ? .light : .dark)
        } else {
            opticalGlass
        }
        #else
        opticalGlass
        #endif
    }

    private var shade: Color {
        return (light ? Color.white : .black).opacity(stronger ? 0.34 : 0.12)
    }

    private var opticalGlass: some View {
        ZStack {
            shape.fill(role == .folder ? Material.ultraThin : Material.regular)
                .environment(\.colorScheme, light ? .light : .dark)
                .opacity(0.91)
            shape.fill(shade)
            shape.fill(LinearGradient(colors: [.white.opacity(0.12), .clear, .white.opacity(0.055)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.09),
                .black.opacity(0.10), .white.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: stronger ? 1.4 : 0.85)
        }
        .background(shape.fill(.black.opacity(0.045)).shadow(color: .black.opacity(0.20), radius: 5, y: 2))
    }
}

struct LCHomeIconRim: View {
    let side: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        if !opaque {
            RoundedRectangle(cornerRadius: side * 0.224, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.57), .white.opacity(0.08),
                    .clear, .white.opacity(0.34)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
