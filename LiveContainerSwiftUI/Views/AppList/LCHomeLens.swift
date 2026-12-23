// LiveContainer Home • 2026-12-23
import SwiftUI

// Share the wallpaper description, never a screen capture. Each lens reads
// only its own region, including the correct aspect fill and dimming.
struct LCHomeGlassCanvas {
    let wallpaper: LCHomeWallpaper
    let frame: CGRect

    init(_ wallpaper: LCHomeWallpaper, in proxy: GeometryProxy, fullBleed: Bool) {
        self.wallpaper = wallpaper
        let box = proxy.frame(in: .global)
        let safe = proxy.safeAreaInsets
        frame = fullBleed ? CGRect(x: box.minX - safe.leading, y: box.minY - safe.top,
                                    width: box.width + safe.leading + safe.trailing,
                                    height: box.height + safe.top + safe.bottom) : box
    }
}

private struct LCHomeGlassKey: EnvironmentKey {
    static let defaultValue: LCHomeGlassCanvas? = nil
}

extension EnvironmentValues {
    var homeGlassCanvas: LCHomeGlassCanvas? {
        get { self[LCHomeGlassKey.self] }
        set { self[LCHomeGlassKey.self] = newValue }
    }
}

private final class LCHomeLensBundle: NSObject {}

private struct LCHomeTransmission: View {
    let canvas: LCHomeGlassCanvas
    let dock: Bool
    let lean: CGFloat

    // The Metal library lives in LiveContainerSwiftUI.framework in the IPA
    // and in the main bundle of the standalone simulator host.
    private static let bundle = Bundle(for: LCHomeLensBundle.self)
    private static let hasShader = bundle.url(forResource: "default", withExtension: "metallib") != nil

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let size = proxy.size
            let margin: CGFloat = 12
            // Crop at draw time. GraphicsContext only renders this small
            // texture, never a full-screen overlay or a copy of the icon grid.
            let region = Canvas { context, regionSize in
                context.translateBy(x: canvas.frame.minX - frame.midX + regionSize.width / 2,
                                    y: canvas.frame.minY - frame.midY + regionSize.height / 2)
                canvas.wallpaper.paint(in: &context, size: canvas.frame.size)
            }
            .frame(width: size.width + 2 * margin, height: size.height + 2 * margin)
            .blur(radius: dock ? 2.45 : 1.0, opaque: true)
            .saturation(dock ? 1.24 : 1.10)
            Group {
                if #available(iOS 17.0, *), Self.hasShader {
                    let lens = ShaderFunction(library: .bundle(Self.bundle), name: "lcHomeLens")
                    region.distortionEffect(Shader(function: lens, arguments: [
                        .float2(Float(size.width), Float(size.height)), .float(dock ? 1 : 0), .float(Float(lean))
                    ]), maxSampleOffset: CGSize(width: 10, height: 10))
                } else {
                    region.scaleEffect(dock ? 1.03 : 1.07)
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }
}

struct LCHomeLens<S: InsettableShape>: View {
    let shape: S
    let dock: Bool
    let darkInk: Bool
    let contrast: Bool
    var lean: CGFloat = 0
    @Environment(\.homeGlassCanvas) private var canvas

    private var native: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    private var tint: Color {
        if contrast { return darkInk ? .white.opacity(0.52) : .black.opacity(0.42) }
        if darkInk { return .black.opacity(native ? 0.06 : 0.105) }
        return .white.opacity((dock ? 0.165 : 0.185) - (native ? 0.045 : 0))
    }

    // Opposite specular arcs with a darker side wall. The two highlights
    // move in opposite directions as the search capsule tilts.
    private var glint: LinearGradient {
        LinearGradient(stops: [
            .init(color: .white.opacity(0.73), location: 0),
            .init(color: .white.opacity(0.39), location: 0.14),
            .init(color: .white.opacity(0.07), location: 0.32),
            .init(color: .black.opacity(0.22), location: 0.5),
            .init(color: .white.opacity(0.07), location: 0.68),
            .init(color: .white.opacity(0.42), location: 0.86),
            .init(color: .white.opacity(0.80), location: 1)
        ], startPoint: UnitPoint(x: 0.49 + lean * 0.055, y: 0),
           endPoint: UnitPoint(x: 0.51 - lean * 0.055, y: 1))
    }

    var body: some View {
        ZStack {
            shape.fill(.black.opacity(0.14))
                .shadow(color: .black.opacity(0.30), radius: dock ? 6 : 2, y: dock ? 3 : 1)
            if let canvas {
                LCHomeTransmission(canvas: canvas, dock: dock, lean: lean).clipShape(shape)
            } else {
                shape.fill(.ultraThinMaterial)
            }
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                Color.clear.glassEffect(.clear, in: shape)
                    .environment(\.colorScheme, darkInk ? .light : .dark)
            }
            #endif
            shape.fill(tint)
            // A soft reflection just inside the rim and a fine dark boundary
            // outside it keep a curved edge on solid and bright wallpapers.
            shape.strokeBorder(glint, lineWidth: dock ? 3.6 : 2)
                .blur(radius: dock ? 2.8 : 1.4).opacity(0.23).clipShape(shape)
            shape.strokeBorder(.black.opacity(darkInk ? 0.42 : 0.32), lineWidth: 0.48)
            shape.inset(by: 0.40).stroke(glint, lineWidth: contrast ? 1.2 : 0.63)
        }
    }
}
