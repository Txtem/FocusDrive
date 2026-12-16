import SwiftUI

enum SheetDetent: CaseIterable {
    /// Nur der Kopf ist zu sehen.
    case collapsed
    case half
    case full

    func height(collapsed: CGFloat, available: CGFloat) -> CGFloat {
        switch self {
        case .collapsed: return min(collapsed, available)
        case .half: return min(max(collapsed, available * 0.58), available)
        case .full: return available
        }
    }
}

/// Hochziehbares Blatt über der Karte. Ein eigenes Blatt statt `.sheet`, weil das die Tab-Leiste verdecken würde.
/// Gescrollt wird der Inhalt erst, wenn das Blatt ganz oben ist; vorher zieht jede Bewegung am Blatt selbst.
struct BottomSheet<Header: View, Content: View>: View {
    @Binding var detent: SheetDetent
    /// Höhe des eingeklappten Blatts, damit die Karte darüber passend ausgerichtet werden kann.
    @Binding var collapsedHeight: CGFloat
    /// Wechselt der Wert, beginnt der Inhalt wieder ganz oben.
    private let contentID: AnyHashable
    private let header: Header
    private let content: Content

    @GestureState(resetTransaction: Transaction(animation: .snappy)) private var drag: CGFloat = 0

    init(
        detent: Binding<SheetDetent>,
        collapsedHeight: Binding<CGFloat>,
        contentID: AnyHashable,
        @ViewBuilder header: () -> Header,
        @ViewBuilder content: () -> Content
    ) {
        _detent = detent
        _collapsedHeight = collapsedHeight
        self.contentID = contentID
        self.header = header()
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height
            let visible = visibleHeight(available: available)
            let fullness = coverage(visible: visible, available: available)

            ZStack(alignment: .top) {
                // Ganz oben nimmt das Blatt auch den Bereich hinter der Statusleiste ein.
                Theme.sheet
                    .opacity(fullness)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                sheet(visible: visible)
                    .frame(height: available, alignment: .top)
                    .background(background(fullness: fullness))
                    .contentShape(Rectangle())
                    .gesture(dragGesture(available: available), including: detent == .full ? .subviews : .all)
                    .offset(y: available - visible)
            }
            // `GeometryReader` richtet oben aus; was unten übersteht, liegt hinter der Tab-Leiste.
            .frame(height: available, alignment: .top)
        }
    }

    private func sheet(visible: CGFloat) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                handle
                header
                    .padding(.horizontal, 18)
                    .padding(.bottom, 14)
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: SheetHeaderHeightKey.self, value: proxy.size.height)
                }
            }
            .contentShape(Rectangle())
            .modifier(HeaderDrag(isActive: detent == .full, gesture: headerGesture))
            .onPreferenceChange(SheetHeaderHeightKey.self) { collapsedHeight = $0 }

            scrollingContent
                // Eingeklappt soll nichts unter der Tab-Leiste hervorschauen.
                .opacity(Double(min(max((visible - collapsedHeight) / 60, 0), 1)))
        }
    }

    private var handle: some View {
        Button {
            withAnimation(.snappy) { detent = detent == .collapsed ? .half : .collapsed }
        } label: {
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detent == .collapsed ? "Statistik hochziehen" : "Statistik einklappen")
        .accessibilityIdentifier("sheetHandle")
    }

    private var scrollingContent: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 0) {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: SheetScrollKey.self,
                            value: proxy.frame(in: .named(Self.scrollSpace)).minY
                        )
                    }
                    .frame(height: 0)
                    .id(Self.topID)
                    content
                }
            }
            .id(contentID)
            .coordinateSpace(name: Self.scrollSpace)
            .scrollDisabled(detent != .full)
            .scrollIndicators(detent == .full ? .automatic : .hidden)
            .onPreferenceChange(SheetScrollKey.self) { offset in
                // Über den Anfang hinaus nach unten gezogen: Blatt wieder halb einklappen.
                if offset > 80, detent == .full {
                    withAnimation(.snappy) { detent = .half }
                }
            }
            .onChange(of: detent) {
                if detent != .full { scroller.scrollTo(Self.topID, anchor: .top) }
            }
        }
    }

    private func background(fullness: Double) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 28 * (1 - fullness),
            topTrailingRadius: 28 * (1 - fullness),
            style: .continuous
        )
        return ZStack {
            shape.fill(.regularMaterial)
            shape.fill(Theme.sheet.opacity(0.35 + 0.65 * fullness))
            shape.strokeBorder(Theme.panelStroke.opacity(1 - fullness))
        }
    }

    // MARK: - Ziehen

    private func visibleHeight(available: CGFloat) -> CGFloat {
        let base = detent.height(collapsed: collapsedHeight, available: available)
        return min(max(base - drag, min(collapsedHeight, available)), available)
    }

    /// 0 = Karte sichtbar, 1 = Blatt füllt den Bildschirm.
    private func coverage(visible: CGFloat, available: CGFloat) -> Double {
        guard available > 0 else { return 0 }
        return Double(min(max((visible / available - 0.85) / 0.15, 0), 1))
    }

    private func dragGesture(available: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($drag) { value, state, _ in
                state = value.translation.height
            }
            .onEnded { value in
                let collapsed = collapsedHeight
                let target = detent.height(collapsed: collapsed, available: available) - value.predictedEndTranslation.height
                let nearest = SheetDetent.allCases.min { a, b in
                    abs(a.height(collapsed: collapsed, available: available) - target)
                        < abs(b.height(collapsed: collapsed, available: available) - target)
                }
                withAnimation(.snappy) { detent = nearest ?? .collapsed }
            }
    }

    /// Ganz oben gehört der Inhalt dem Scrollen, nur der Kopf zieht noch am Blatt.
    private var headerGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($drag) { value, state, _ in
                state = value.translation.height
            }
            .onEnded { value in
                let distance = value.predictedEndTranslation.height
                withAnimation(.snappy) {
                    if distance > 500 {
                        detent = .collapsed
                    } else if distance > 90 {
                        detent = .half
                    }
                }
            }
    }

    private static var scrollSpace: String { "sheetScroll" }
    private static var topID: String { "sheetTop" }
}

private struct HeaderDrag<G: Gesture>: ViewModifier {
    let isActive: Bool
    let gesture: G

    func body(content: Content) -> some View {
        content.gesture(gesture, including: isActive ? .all : .subviews)
    }
}

private struct SheetHeaderHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct SheetScrollKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value += nextValue()
    }
}
