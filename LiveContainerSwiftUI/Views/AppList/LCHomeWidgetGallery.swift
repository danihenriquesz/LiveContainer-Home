import SwiftUI
import UIKit

private typealias WidgetText = LCHomeWidgetText

struct LCHomeWidgetGallery: View {
    let seed: LCHomeWidget
    let modifying: Bool
    let site: (LCHomeWidget) -> LCHomeDragSite
    let close: () -> Void
    let add: (LCHomeWidget) -> Void
    @State private var query = ""
    @State private var detail: Bool
    @State private var selected: Int = 0
    @State private var provider: LCHomeWidget.Face
    @State private var city = LCHomeWidget.defaultCity
    @State private var slide: CGFloat = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque

    init(seed: LCHomeWidget, modifying: Bool, site: @escaping (LCHomeWidget) -> LCHomeDragSite,
         close: @escaping () -> Void, add: @escaping (LCHomeWidget) -> Void) {
        self.seed = seed
        self.modifying = modifying
        self.site = site
        self.close = close
        self.add = add
        _detail = State(initialValue: modifying)
        _provider = State(initialValue: seed.face)
        _city = State(initialValue: seed.cityIdentifier ?? LCHomeWidget.defaultCity)
        if modifying {
            let all = Self.choices(seed.face, editing: seed)
            _selected = State(initialValue: all.firstIndex { $0.0 == seed.face && $0.1 == seed.size } ?? 0)
        }
    }

    private typealias Option = (LCHomeWidget.Face, LCHomeWidget.Size)
    private static func choices(_ kind: LCHomeWidget.Face, editing original: LCHomeWidget? = nil) -> [Option] {
        // Keep the ten clock previews in order, even after resizing on Home.
        var result: [Option]
        if kind.isCalendar {
            result = LCHomeWidget.Size.allCases.flatMap { size -> [Option] in [(.calendar, size), (.date, size)] }
        } else {
            result = [(.digital, .small), (.clock, .small), (.simple, .small), (.square, .small),
                      (.cityDigital, .small), (.city, .small), (.citySimple, .small), (.citySquare, .small),
                      (.world, .small), (.world, .medium)]
        }
        if let original, !result.contains(where: { $0.0 == original.face && $0.1 == original.size }) {
            result.append((original.face, original.size))
        }
        return result
    }

    private func widget(_ option: Option) -> LCHomeWidget {
        var result = seed
        result.face = option.0
        result.size = option.1
        result.cityIdentifier = option.0.isCity ? city : nil
        return result
    }

    var body: some View {
        GeometryReader { proxy in
            let inset = proxy.size.height > 540 ? proxy.size.height * 0.075 : 4
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.43).ignoresSafeArea().onTapGesture(perform: close)
                VStack(spacing: 0) {
                    Capsule().fill(Color.white.opacity(0.28)).frame(width: 34, height: 5)
                        .frame(maxWidth: .infinity).frame(height: 25)
                        .contentShape(Rectangle())
                        .gesture(DragGesture().onChanged { slide = max(0, $0.translation.height) }
                            .onEnded { v in
                                if v.predictedEndTranslation.height > 125 { close() }
                                else { withAnimation(.spring()) { slide = 0 } }
                            })
                    if detail { carousel } else { browser }
                }
                .frame(width: min(proxy.size.width, 600), height: max(1, proxy.size.height - inset))
                .background {
                    ZStack {
                        if opaque { Color(white: 0.16) }
                        else {
                            Rectangle().fill(.regularMaterial)
                            Color(white: 0.13, opacity: 0.56)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .background(Color(white: 0.14).padding(.top, 40).ignoresSafeArea(edges: .bottom).opacity(opaque ? 1 : 0.48))
                }
                .offset(y: slide)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .buttonStyle(.plain)
        .foregroundColor(.white)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { back() }
    }

    // A provider row opens the first model. A featured tile opens exactly
    // that model, including its size. Editing uses the saved model above.
    private func choose(_ face: LCHomeWidget.Face, size: LCHomeWidget.Size? = nil) {
        focused = false
        let all = Self.choices(face)
        provider = face
        selected = size.flatMap { value in all.firstIndex { $0.0 == face && $0.1 == value } } ?? 0
        withAnimation(reduced ? nil : .spring(response: 0.37, dampingFraction: 0.89)) { detail = true }
    }

    private func back() {
        if modifying || !detail { close() }
        else { withAnimation(reduced ? nil : .easeInOut(duration: 0.25)) { detail = false } }
    }

    private func symbol(_ face: LCHomeWidget.Face, side: CGFloat) -> some View {
        LCHomeWidgetArt(face: face.isCalendar ? .date : .clock, live: false)
            .frame(width: side, height: side)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var browser: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let providers: [LCHomeWidget.Face] = [.calendar, .clock]
        let matches = providers.filter { kind in
            term.isEmpty || kind.provider.localizedStandardContains(term) || Self.choices(kind).contains {
                $0.0.title.localizedStandardContains(term)
            }
        }
        return VStack(spacing: 7) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField(WidgetText.search, text: $query)
                        .focused($focused)
                        .textInputAutocapitalization(.never).disableAutocorrection(true)
                        .submitLabel(.search)
                        .accessibilityIdentifier("home.widgetSearch")
                        .onSubmit { if matches.count == 1, let first = matches.first { choose(first) } }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("lc.home.clear".loc)
                    }
                }
                .padding(.horizontal, 12).frame(height: 44)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                if focused || !query.isEmpty {
                    Button("lc.common.cancel".loc) { focused = false; query = "" }
                }
            }
            .padding(.horizontal, 24)
            ScrollView {
                VStack(spacing: 0) {
                    if term.isEmpty && !focused {
                        HStack(alignment: .top, spacing: 18) {
                            featured(.clock, size: .small)
                            featured(.calendar, size: .small)
                        }
                        featured(.world, size: .medium)
                    }
                    ForEach(matches, id: \.self) { kind in
                        Button { choose(kind) } label: {
                            HStack(spacing: 14) {
                                symbol(kind, side: 42)
                                Text(verbatim: kind.provider).font(.body.weight(.medium))
                                Spacer()
                            }
                            .frame(height: 66).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("home.provider." + kind.rawValue)
                        Divider().padding(.leading, 56)
                    }
                    if matches.isEmpty { Text(WidgetText.empty).padding(.top, 30) }
                }
                .padding(.horizontal, 24).padding(.vertical, 12)
            }
        }
        .transition(.opacity)
    }

    private func featured(_ face: LCHomeWidget.Face, size: LCHomeWidget.Size) -> some View {
        let sample = widget((face, size))
        return VStack(spacing: 5) {
            LCHomeWidgetArt(face: face, site: site(sample), identifier: "home.featured." + face.rawValue,
                           tap: { choose(face, size: size) })
                .aspectRatio(size == .small ? 1 : 2.12, contentMode: .fit)
                .shadow(color: .black.opacity(0.27), radius: 11, y: 6)
            Text(verbatim: face.provider).font(.caption.weight(.medium))
            Text(verbatim: face.title).font(.caption2).foregroundColor(.secondary)
        }
        .padding(.bottom, 17)
    }

    private var carousel: some View {
        let variants = Self.choices(provider, editing: modifying ? seed : nil)
        let current = widget(variants[min(selected, variants.count - 1)])
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                symbol(provider, side: 26)
                Text(verbatim: provider.provider).font(.subheadline.weight(.semibold))
                Spacer()
                Button(action: back) {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                        .frame(width: 29, height: 29).background(Color.white.opacity(0.14), in: Circle())
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("lc.common.cancel".loc)
                .accessibilityIdentifier("home.widgetBack")
            }
            .padding(.horizontal, 19)
            if #available(iOS 17, *) {
                previewStrip(variants)
            } else {
                TabView(selection: $selected) {
                    ForEach(variants.indices, id: \.self) { index in
                        samplePage(widget(variants[index]), active: index == selected).tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            if current.face.isCity {
                Picker(LCHomeWidgetText.city, selection: $city) {
                    ForEach(LCHomeWidget.cities, id: \.self) { zone in
                        Text(verbatim: LCHomeWidget.cityName(zone)).tag(zone)
                    }
                }
                .pickerStyle(.menu)
                .tint(.orange)
                .accessibilityIdentifier("home.chooseCity")
            }
            HStack(spacing: 7) {
                ForEach(variants.indices, id: \.self) { i in
                    Circle().fill(Color.white.opacity(selected == i ? 1 : 0.45)).frame(width: 7, height: 7)
                }
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(selected + 1) / \(variants.count)")
            .accessibilityIdentifier("home.widgetPage")
            .accessibilityAdjustableAction { direction in
                selected = min(variants.count - 1, max(0, selected + (direction == .increment ? 1 : -1)))
            }
            Button { add(current) } label: {
                Label(modifying ? LCHomeFolderText.done : WidgetText.add,
                      systemImage: modifying ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.headline).frame(maxWidth: .infinity).frame(height: 50)
                    .background(provider.isCalendar ? Color.red : Color.orange, in: Capsule())
            }
            .accessibilityIdentifier("home.addWidget")
            .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .transition(reduced ? .opacity : .move(edge: .bottom))
    }

    @available(iOS 17, *)
    private func previewStrip(_ variants: [Option]) -> some View {
        let selection = Binding<Int?>(get: { selected }, set: { id in
            if let id, variants.indices.contains(id) { selected = id }
        })
        return GeometryReader { space in
            let width = space.size.width
            let stride = width * (provider.isCalendar ? 0.91 : 0.665)
            let inset = (width - stride) / 2
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(variants.indices, id: \.self) { index in
                            let option = variants[index]
                            samplePage(widget(option), active: selected == index, screen: width)
                                .frame(width: stride, height: space.size.height)
                                .id(index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .safeAreaPadding(.horizontal, inset)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollPosition(id: selection, anchor: .center)
                .onAppear {
                    guard selected != 0 else { return }
                    // Settle an existing widget or featured tile before the
                    // sheet slides up, without animating through earlier faces.
                    var tx = Transaction(animation: nil)
                    tx.disablesAnimations = true
                    withTransaction(tx) { reader.scrollTo(selected, anchor: .center) }
                }
            }
        }
    }

    private func samplePage(_ sample: LCHomeWidget, active: Bool, screen: CGFloat? = nil) -> some View {
        GeometryReader { space in
            let compact = space.size.height < 270
            let w = min(390, max(1, (screen ?? space.size.width) - 56))
            let aspect: CGFloat = sample.size == .medium ? 2.13 : 1
            let available = max(30, space.size.height - (compact ? 45 : 116))
            let wide = sample.face.isCalendar ? w : min(w, (screen ?? space.size.width) * 0.80)
            let width = min(sample.size == .small ? w * 0.48 : wide, available * aspect)
            VStack(spacing: 8) {
                Text(verbatim: sample.face.title).font(compact ? .headline : .title2.bold())
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.top, compact ? 0 : 14)
                if !compact {
                    Text(verbatim: sample.face.detail).font(.subheadline).foregroundColor(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                }
                Spacer(minLength: 0)
                LCHomeWidgetArt(face: sample.face, city: sample.cityIdentifier, site: modifying || !active ? nil : site(sample), live: active,
                                identifier: active ? "home.widgetPreview" : "")
                    .frame(width: width, height: width / aspect)
                    .shadow(color: .black.opacity(0.3), radius: 16, y: 7)
                Spacer(minLength: 0)
            }
            .frame(width: space.size.width, height: space.size.height)
            .accessibilityHidden(!active)
        }
    }
}

struct LCHomeWidgetGrip: View {
    let size: LCHomeWidget.Size
    let resize: (LCHomeWidget.Size) -> Void
    @GestureState private var translation = CGSize.zero
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let scale: CGFloat = direction == .rightToLeft ? -1 : 1
        return Path { path in
            path.move(to: CGPoint(x: 18, y: 37))
            path.addQuadCurve(to: CGPoint(x: 37, y: 18), control: CGPoint(x: 37, y: 37))
        }
        .stroke(Color(white: 0.71), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        .shadow(color: .black.opacity(0.25), radius: 2)
        .frame(width: 44, height: 44)
        .scaleEffect(x: scale, y: 1)
        .contentShape(Rectangle())
        .offset(x: 6 * scale + translation.width * 0.28, y: 6 + translation.height * 0.28)
        .highPriorityGesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($translation) { value, state, _ in state = value.translation }
            .onEnded { v in
                let x = v.translation.width * scale
                let y = v.translation.height
                if x < -27 { resize(.small) }
                else if y > 32 { resize(.large) }
                else if x > 27 || y < -27 { resize(.medium) }
            })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetText.resize)
        .accessibilityValue(size.title)
        .accessibilityAdjustableAction { dir in
            let all = LCHomeWidget.Size.allCases
            let i = all.firstIndex(of: size) ?? 0
            resize(all[min(all.count - 1, max(0, i + (dir == .increment ? 1 : -1)))])
        }
    }
}
