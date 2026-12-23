// An independent background keeps app artwork, hit testing, drag previews
// and text out of the optical pass. The glass choice also works on iOS 15–18.
import SwiftUI

enum LCHomeSurfaceRole { case indicator, dock, folder, field }

struct LCHomeSurface<S: InsettableShape>: View {
    let style: LCHomeLauncherStyle
    let role: LCHomeSurfaceRole
    let shape: S
    var darkInk = false

    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    private var light: Bool { role == .field ? scheme == .light : darkInk }
    private var stronger: Bool { contrast == .increased }

    var body: some View {
        Group {
            if opaque {
                shape.fill(Color(white: light ? 0.88 : 0.17))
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
            shape.fill(.regularMaterial).environment(\.colorScheme, .dark)
                .overlay(shape.fill(Color.white.opacity(0.06)))
                .overlay(shape.strokeBorder(.white.opacity(0.13), lineWidth: 0.7))
        case .field:
            shape.fill(.regularMaterial)
        }
    }

    @ViewBuilder private var glass: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if role == .folder || role == .field {
                Color.clear.glassEffect(.regular, in: shape)
                    .environment(\.colorScheme, light ? .light : .dark)
            } else {
                // Clear glass leaves wallpaper detail visible through the Dock.
                shape.fill(shade).glassEffect(.clear, in: shape)
            }
        } else {
            opticalGlass
        }
        #else
        opticalGlass
        #endif
    }

    private var shade: Color {
        if role == .dock { return Color.white.opacity(stronger ? 0.17 : 0.045) }
        return (light ? Color.white : .black).opacity(stronger ? 0.34 : 0.12)
    }

    private var opticalGlass: some View {
        // These highlights use the local bounds, so they follow the capsule
        // continuously. No bitmap snapshots or per-frame wallpaper filtering.
        let frosted = role == .folder || role == .field
        return ZStack {
            shape.fill(frosted ? Material.regular : .ultraThin)
                .environment(\.colorScheme, light ? .light : .dark)
                .opacity(frosted ? 0.91 : (stronger ? 0.71 : 0.27))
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
