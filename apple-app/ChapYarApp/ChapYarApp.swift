import SwiftUI

enum ChapYarTab: String, CaseIterable, Identifiable {
    case print = "ارسال چاپ"
    case queue = "صف چاپ"
    case printers = "پرینترها"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .print: return "doc.on.doc.fill"
        case .queue: return "list.bullet.rectangle.portrait"
        case .printers: return "server.rack"
        }
    }
}

@main
struct ChapYarAppleApp: App {
    @StateObject private var store = ChapYarStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.font, .chapYar(15))
                .preferredColorScheme(store.themeOverride)
                .tint(ChapYarColors.orangePrimary)
                .onOpenURL { url in
                    if url.scheme == "chapyar" {
                        Task { await store.consumeSharedInbox() }
                    } else if url.isFileURL {
                        Task { await store.importExternalFileURLs([url]) }
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task {
                            await store.consumeSharedInbox()
                            await store.loadAll()
                        }
                    }
                }
        }
    }
}

struct RootContainerView: View {
    @EnvironmentObject private var store: ChapYarStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var currentScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection

    @Namespace private var tabNamespace
    @State private var activeTab: ChapYarTab = .print
    @State private var showServerSheet = false
    @State private var showPrinterSwitcher = false
    @State private var showSplash = true
    @State private var bottomSafeInset: CGFloat = 34
    @State private var tabBarWidth: CGFloat = 260
    @State private var isDraggingTab = false
    @State private var dragLensCenterX: CGFloat? = nil
    @State private var lastDragX: CGFloat? = nil
    @State private var hoveredTabDuringDrag: ChapYarTab? = nil
    @State private var isLensHopping = false
    @State private var lensStretchX: CGFloat = 1.0
    @State private var lensHopToken = 0

    var body: some View {
        ZStack {
            if sizeClass == .regular {
                iPadLayout
            } else {
                iPhoneLayout
            }

            if showSplash {
                SplashOverlayView()
                    .transition(.opacity.combined(with: .scale(scale: 1.03)))
                    .zIndex(99)
            }

            if let toast = store.toastMessage {
                VStack {
                    ToastBannerView(message: toast, isError: store.isErrorToast)
                        .padding(.top, 8)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(50)
                .task(id: toast) {
                    try? await Task.sleep(nanoseconds: 3_200_000_000)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        store.toastMessage = nil
                    }
                }
            }
        }
        .sheet(isPresented: $showServerSheet) {
            ServerSettingsSheet()
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .sheet(isPresented: $showPrinterSwitcher) {
            PrinterSwitcherSheet(onOpenServer: {
                showPrinterSwitcher = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    showServerSheet = true
                }
            })
            .environmentObject(store)
            .environment(\.layoutDirection, .rightToLeft)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .task {
            // Immediate non-blocking startup
            Task {
                await store.consumeSharedInbox()
                await store.loadAll()
            }

            try? await Task.sleep(nanoseconds: 260_000_000)
            withAnimation(.easeOut(duration: 0.25)) {
                showSplash = false
            }

            // Poll server connection, printers & active job count every 5 seconds
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if scenePhase == .active {
                    await store.loadAll()
                }
            }
        }
    }

    // MARK: - iPhone Layout: Native NavigationStack + Floating Liquid Glass Capsule + Detached Print Circle
    private var iPhoneLayout: some View {
        ZStack(alignment: .bottom) {
            NavigationStack {
                ZStack {
                    Group {
                        switch activeTab {
                        case .print:
                            PrintScreenView(onPrinted: {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                                    activeTab = .queue
                                }
                            })
                        case .queue:
                            QueueScreenView()
                        case .printers:
                            PrintersScreenView()
                        }
                    }
                    .id(activeTab)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .trailing)),
                            removal: .opacity.combined(with: .scale(scale: 0.97))
                        )
                    )
                    .safeAreaPadding(.bottom, 64)
                }
                .animation(.spring(response: 0.34, dampingFraction: 0.84), value: activeTab)
                .appNavigationChrome(
                    title: activeTab == .print ? "چاپ‌یار" : activeTab.rawValue,
                    store: store,
                    currentScheme: currentScheme,
                    onOpenServer: { showServerSheet = true },
                    onOpenPrinterSwitcher: { showPrinterSwitcher = true }
                )
            }

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                liquidGlassBottomBarWithDetachedPrint
                    .padding(.horizontal, 20)
                    .padding(.bottom, bottomSafeInset > 20 ? 20 : 12)
            }
            .ignoresSafeArea(.all, edges: .bottom)
        }
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { bottomSafeInset = geo.safeAreaInsets.bottom }
                    .onChange(of: geo.safeAreaInsets.bottom) { _, newValue in
                        bottomSafeInset = newValue
                    }
            }
        }
    }

    // MARK: - iPad Layout: Native TabView Sidebar Adaptable
    @ViewBuilder
    private var iPadLayout: some View {
        let tabs = TabView(selection: $activeTab) {
            NavigationStack {
                PrintScreenView(onPrinted: {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                        activeTab = .queue
                    }
                })
                .appNavigationChrome(
                    title: "چاپ‌یار",
                    store: store,
                    currentScheme: currentScheme,
                    onOpenServer: { showServerSheet = true },
                    onOpenPrinterSwitcher: { showPrinterSwitcher = true }
                )
            }
            .tabItem { Label(ChapYarTab.print.rawValue, systemImage: ChapYarTab.print.icon) }
            .tag(ChapYarTab.print)

            NavigationStack {
                QueueScreenView()
                    .appNavigationChrome(
                        title: "صف چاپ",
                        store: store,
                        currentScheme: currentScheme,
                        onOpenServer: { showServerSheet = true },
                        onOpenPrinterSwitcher: { showPrinterSwitcher = true }
                    )
            }
            .tabItem { Label(ChapYarTab.queue.rawValue, systemImage: ChapYarTab.queue.icon) }
            .badge(store.activeJobsCount > 0 ? store.activeJobsCount : 0)
            .tag(ChapYarTab.queue)

            NavigationStack {
                PrintersScreenView()
                    .appNavigationChrome(
                        title: "پرینترها",
                        store: store,
                        currentScheme: currentScheme,
                        onOpenServer: { showServerSheet = true },
                        onOpenPrinterSwitcher: { showPrinterSwitcher = true }
                    )
            }
            .tabItem { Label(ChapYarTab.printers.rawValue, systemImage: ChapYarTab.printers.icon) }
            .tag(ChapYarTab.printers)
        }

        if #available(iOS 18.0, *) {
            tabs.tabViewStyle(.sidebarAdaptable)
        } else {
            tabs
        }
    }

    // MARK: - Liquid Glass Bottom Bar (Real iOS 26 Clear Refractive Morphing Lens + Detached Print Circle)
    @ViewBuilder
    private var liquidGlassBottomBarWithDetachedPrint: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 12) {
                bottomBarRow
            }
        } else {
            bottomBarRow
        }
        #else
        bottomBarRow
        #endif
    }

    private func rubberBand(_ value: CGFloat, min minVal: CGFloat, max maxVal: CGFloat) -> CGFloat {
        if value < minVal {
            return minVal - (minVal - value) * 0.22
        }
        if value > maxVal {
            return maxVal + (value - maxVal) * 0.22
        }
        return value
    }

    private func selectTab(_ tab: ChapYarTab) {
        let needsChange = activeTab != tab
        ChapYarHaptics.light()
        lensHopToken += 1
        let token = lensHopToken

        // Stage 1: Pop optical Liquid Glass droplet up, stretch horizontally, and launch toward target tab
        withAnimation(.interpolatingSpring(mass: 0.65, stiffness: 320, damping: 20)) {
            isLensHopping = true
            lensStretchX = needsChange ? 1.20 : 1.10
            activeTab = tab
        }

        // Stage 2: Smoothly melt droplet back into the resting pill inside target tab slot
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard token == lensHopToken, !isDraggingTab else { return }
            withAnimation(.interpolatingSpring(mass: 0.72, stiffness: 250, damping: 18)) {
                isLensHopping = false
                lensStretchX = 1.0
            }
        }

        if tab == .queue { Task { await store.loadJobs(silent: true) } }
        if tab == .printers { Task { await store.loadPrinters(silent: true) } }
    }

    private var bottomBarRow: some View {
        let orderedTabs: [ChapYarTab] = layoutDirection == .rightToLeft ? Array(ChapYarTab.allCases.reversed()) : ChapYarTab.allCases
        let count = max(1, orderedTabs.count)
        let innerWidth = max(1, tabBarWidth - 8)
        let slotWidth = innerWidth / CGFloat(count)
        let displayedTab = hoveredTabDuringDrag ?? activeTab
        let activeIndex = orderedTabs.firstIndex(of: activeTab) ?? 0
        let restingCenterX = (CGFloat(activeIndex) + 0.5) * slotWidth
        let currentCenterX = dragLensCenterX ?? restingCenterX
        let lensElevated = isDraggingTab || isLensHopping
        let lensOffsetX = currentCenterX - slotWidth / 2

        return HStack(spacing: 10) {
            // Standard Apple iOS 26 Floating Liquid Glass Tab Bar (62pt tall) with real optical morphing droplet
            ZStack(alignment: .leading) {
                // Layer 1: Calm translucent glass track
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .liquidGlassCapsule(interactive: false)

                // Layer 1.5: Resting tinted pill underneath icons
                Capsule()
                    .fill(
                        currentScheme == .dark
                        ? Color.white.opacity(lensElevated ? 0.10 : 0.15)
                        : ChapYarColors.orangePrimary.opacity(lensElevated ? 0.11 : 0.15)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(currentScheme == .dark ? 0.30 : 0.72),
                                        Color.white.opacity(0.05)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .frame(width: slotWidth, height: 54)
                    .scaleEffect(
                        x: lensElevated ? lensStretchX : 1.0,
                        y: lensElevated ? 1.18 : 1.0
                    )
                    .offset(x: lensOffsetX)
                    .padding(.horizontal, 4)
                    .allowsHitTesting(false)

                // Layer 2: Crisp icons & compact labels (magnified slightly when droplet passes over)
                HStack(spacing: 0) {
                    ForEach(orderedTabs) { tab in
                        let selected = displayedTab == tab
                        VStack(spacing: 2) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 19, weight: selected ? .semibold : .regular))
                                .frame(height: 22)
                                .overlay(alignment: .topTrailing) {
                                    if tab == .queue && store.activeJobsCount > 0 {
                                        Circle()
                                            .fill(ChapYarColors.orangePrimary)
                                            .frame(width: 7, height: 7)
                                            .overlay(
                                                Circle().strokeBorder(Color.white, lineWidth: 1.2)
                                            )
                                            .offset(x: -4, y: -1)
                                    }
                                }

                            Text(tab.rawValue)
                                .font(.chapYar(10, weight: selected ? .bold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .environment(\.layoutDirection, .rightToLeft)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .scaleEffect(selected ? (lensElevated ? 1.10 : 1.04) : 0.98)
                        .foregroundStyle(
                            selected
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [ChapYarColors.orangePrimary, ChapYarColors.orangeLight],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            : AnyShapeStyle(Color.primary)
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(tab.rawValue)
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction {
                            selectTab(tab)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .frame(height: 62)

                // Layer 3: True optical refractive clear Liquid Glass droplet lens popping ABOVE icons during tap/drag
                Color.clear
                    .frame(width: slotWidth, height: 54)
                    .liquidGlassClearLens()
                    .overlay(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.18), Color.clear, Color.white.opacity(0.06)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.82), Color.white.opacity(0.14), Color.white.opacity(0.42)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.0
                            )
                    )
                    .shadow(
                        color: Color.black.opacity(currentScheme == .dark ? 0.36 : 0.16),
                        radius: lensElevated ? 14 : 4,
                        x: 0,
                        y: lensElevated ? 6 : 2
                    )
                    .scaleEffect(
                        x: lensElevated ? lensStretchX : 1.0,
                        y: lensElevated ? 1.24 : 1.0
                    )
                    .offset(x: lensOffsetX)
                    .padding(.horizontal, 4)
                    .opacity(lensElevated ? 1.0 : 0.0)
                    .allowsHitTesting(false)

                // Layer 4: Unified zero-delay tap + continuous liquid drag/scrub gesture
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .contentShape(Capsule())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                let localX = value.location.x - 4
                                let clamped = rubberBand(localX, min: slotWidth / 2, max: innerWidth - slotWidth / 2)
                                let deltaX = lastDragX.map { abs(localX - $0) } ?? 0
                                lastDragX = localX

                                let dynamicStretch = min(1.22, max(1.06, 1.06 + deltaX * 0.015))
                                let ratio = max(0, min(0.999, localX / max(1, innerWidth)))
                                let targetIndex = Int(ratio * CGFloat(count))
                                let targetTab = orderedTabs[targetIndex]
                                let hasMoved = abs(value.translation.width) > 6

                                if !isDraggingTab {
                                    lensHopToken += 1
                                    ChapYarHaptics.light()
                                    withAnimation(.interpolatingSpring(mass: 0.60, stiffness: 360, damping: 22)) {
                                        isDraggingTab = true
                                        isLensHopping = false
                                        // Stay lifted at current tab until finger actually drags, so quick taps launch smoothly across the bar
                                        dragLensCenterX = hasMoved ? clamped : restingCenterX
                                        lensStretchX = 1.12
                                    }
                                    if hasMoved {
                                        hoveredTabDuringDrag = targetTab
                                    }
                                } else if hasMoved {
                                    if hoveredTabDuringDrag != targetTab {
                                        hoveredTabDuringDrag = targetTab
                                        ChapYarHaptics.light()
                                    }
                                    withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.72)) {
                                        dragLensCenterX = clamped
                                        lensStretchX = dynamicStretch
                                    }
                                }
                            }
                            .onEnded { value in
                                let localX = value.location.x - 4
                                let ratio = max(0, min(0.999, localX / max(1, innerWidth)))
                                let targetIndex = Int(ratio * CGFloat(count))
                                let targetTab = orderedTabs[targetIndex]
                                let wasQuickTap = abs(value.translation.width) < 10 && abs(value.translation.height) < 10

                                lastDragX = nil
                                hoveredTabDuringDrag = nil

                                if wasQuickTap {
                                    isDraggingTab = false
                                    dragLensCenterX = nil
                                    selectTab(targetTab)
                                } else {
                                    let needsReload = activeTab != targetTab
                                    withAnimation(.interpolatingSpring(mass: 0.70, stiffness: 260, damping: 18)) {
                                        isDraggingTab = false
                                        isLensHopping = false
                                        dragLensCenterX = nil
                                        lensStretchX = 1.0
                                        activeTab = targetTab
                                    }
                                    if needsReload {
                                        if targetTab == .queue { Task { await store.loadJobs(silent: true) } }
                                        if targetTab == .printers { Task { await store.loadPrinters(silent: true) } }
                                    }
                                }
                            }
                    )
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { tabBarWidth = max(1, geo.size.width) }
                        .onChange(of: geo.size.width) { _, newWidth in
                            tabBarWidth = max(1, newWidth)
                        }
                }
            }

            // Detached Liquid Glass Orange Circular "ارسال به پرینتر" Button matching 62pt bar height
            detachedPrintCircleButton
        }
        .frame(height: 62)
        .frame(maxWidth: .infinity)
    }

    private var detachedPrintCircleButton: some View {
        let ready = store.canSubmitPrint
        let fileCount = store.uploadedFiles.count
        return Button {
            ChapYarHaptics.medium()
            if ready {
                Task {
                    if await store.submitPrint() {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                            activeTab = .queue
                        }
                    }
                }
            } else {
                selectTab(.print)
                if fileCount == 0 {
                    ChapYarHaptics.warning()
                    store.showToast("ابتدا فایل را انتخاب کنید", isError: false)
                }
            }
        } label: {
            ZStack {
                if store.submitting {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "printer.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 62, height: 62)
            .modifier(DetachedCircleGlassModifier(isOrangeActive: ready))
            .overlay(alignment: .topTrailing) {
                if fileCount > 0 {
                    Text("\(fileCount)")
                        .font(.chapYar(11, weight: .bold))
                        .foregroundStyle(ChapYarColors.orangePrimary)
                        .frame(minWidth: 20, minHeight: 20)
                        .padding(.horizontal, 4)
                        .background(Color.white, in: Capsule())
                        .overlay(
                            Capsule().strokeBorder(ChapYarColors.orangePrimary.opacity(0.3), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.18), radius: 4, x: 0, y: 2)
                        .offset(x: 2, y: -2)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .scaleEffect(ready ? 1.04 : 1.0)
            .animation(.spring(response: 0.32, dampingFraction: 0.72), value: ready)
            .animation(.spring(response: 0.28, dampingFraction: 0.75), value: fileCount)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("ارسال به پرینتر")
    }
}

private struct DetachedCircleGlassModifier: ViewModifier {
    let isOrangeActive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(
                .regular.tint(ChapYarColors.orangePrimary.opacity(isOrangeActive ? 0.95 : 0.68)).interactive(),
                in: Circle()
            )
        } else {
            fallbackCircle(content)
        }
        #else
        fallbackCircle(content)
        #endif
    }

    @ViewBuilder
    private func fallbackCircle(_ content: Content) -> some View {
        content
            .background(
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    Circle().fill(
                        LinearGradient(
                            colors: [
                                ChapYarColors.orangeLight.opacity(isOrangeActive ? 0.92 : 0.68),
                                ChapYarColors.orangePrimary.opacity(isOrangeActive ? 0.95 : 0.72)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            )
            .overlay(
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.75), Color.white.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
            )
            .shadow(color: ChapYarColors.orangePrimary.opacity(isOrangeActive ? 0.42 : 0.25), radius: 14, x: 0, y: 6)
    }
}

/// Official Apple Liquid Glass Navigation Chrome with warm ambient orange glow from top
/// and centered floating printer capsule selector (inspired by Apple's Locations header pill).
private struct AppNavigationChromeModifier: ViewModifier {
    let title: String
    @ObservedObject var store: ChapYarStore
    let currentScheme: ColorScheme
    let onOpenServer: () -> Void
    let onOpenPrinterSwitcher: () -> Void

    func body(content: Content) -> some View {
        content
            .background(AmbientOrangeBackground())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        ChapYarHaptics.light()
                        onOpenServer()
                    } label: {
                        Image(systemName: connectionIcon)
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .tint(connectionBadgeTint)
                    .accessibilityLabel(connectionText)
                }

                ToolbarItem(placement: .principal) {
                    Button {
                        ChapYarHaptics.light()
                        onOpenPrinterSwitcher()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "printer.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(ChapYarColors.orangePrimary)
                            Text(store.selectedPrinter?.displayName ?? "انتخاب پرینتر")
                                .font(.chapYar(12.5, weight: .bold))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: 195)
                        .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        ChapYarHaptics.light()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            store.setThemeOverride(currentScheme == .dark ? .light : .dark, osScheme: currentScheme)
                        }
                    } label: {
                        Image(systemName: currentScheme == .dark ? "sun.max.fill" : "moon.fill")
                    }
                }
            }
    }

    private var connectionIcon: String {
        switch store.isServerConnected {
        case true: return "wifi"
        case false: return "wifi.slash"
        case nil: return "arrow.triangle.2.circlepath"
        }
    }

    private var connectionBadgeTint: Color {
        switch store.isServerConnected {
        case true: return .green
        case false: return .red
        case nil: return ChapYarColors.orangePrimary
        }
    }

    private var connectionText: String {
        switch store.isServerConnected {
        case true: return "\(store.enabledPrinters.count) پرینتر"
        case false: return "عدم اتصال"
        case nil: return "بررسی..."
        }
    }
}

private extension View {
    func appNavigationChrome(
        title: String,
        store: ChapYarStore,
        currentScheme: ColorScheme,
        onOpenServer: @escaping () -> Void,
        onOpenPrinterSwitcher: @escaping () -> Void
    ) -> some View {
        modifier(
            AppNavigationChromeModifier(
                title: title,
                store: store,
                currentScheme: currentScheme,
                onOpenServer: onOpenServer,
                onOpenPrinterSwitcher: onOpenPrinterSwitcher
            )
        )
    }
}

private struct PrinterSwitcherSheet: View {
    @EnvironmentObject private var store: ChapYarStore
    @Environment(\.dismiss) private var dismiss
    let onOpenServer: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("پرینترهای متصل") {
                    if store.enabledPrinters.isEmpty {
                        Text("پرینتر فعالی یافت نشد.")
                            .font(.chapYar(14))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.enabledPrinters) { printer in
                            let selected = printer.id == store.selectedPrinter?.id
                            Button {
                                ChapYarHaptics.light()
                                store.settings.printerId = printer.id
                                store.settings.paperSize = printer.defaultPaperSize
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "printer.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(selected ? .white : ChapYarColors.orangePrimary)
                                        .frame(width: 36, height: 36)
                                        .background(
                                            selected ? ChapYarColors.orangePrimary : ChapYarColors.orangePrimary.opacity(0.14),
                                            in: Circle()
                                        )

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(printer.displayName)
                                            .font(.chapYar(14.5, weight: .bold))
                                            .foregroundStyle(.primary)
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(printer.isOffline ? Color.red : Color.green)
                                                .frame(width: 7, height: 7)
                                            Text("\(printer.liveStatus) • \(printer.defaultPaperSize)")
                                                .font(.chapYar(12))
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    Spacer()

                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(ChapYarColors.orangePrimary)
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section {
                    Button {
                        ChapYarHaptics.medium()
                        Task { await store.syncPrinters() }
                    } label: {
                        Label("همگام‌سازی پرینترهای ویندوز", systemImage: "arrow.triangle.2.circlepath")
                            .font(.chapYar(14, weight: .semibold))
                            .foregroundStyle(ChapYarColors.orangePrimary)
                    }

                    Button {
                        onOpenServer()
                    } label: {
                        Label("تنظیمات آدرس سرور", systemImage: "network")
                            .font(.chapYar(14, weight: .medium))
                            .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("انتخاب پرینتر")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("بستن") { dismiss() }
                        .font(.chapYar(14))
                }
            }
        }
    }
}

private struct SplashOverlayView: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            ChapYarColors.groupedBackground.ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(ChapYarColors.orangePrimary.opacity(0.35), lineWidth: 2)
                        .frame(width: 92, height: 92)
                        .scaleEffect(pulse ? 1.16 : 0.94)
                        .opacity(pulse ? 0 : 0.9)

                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [ChapYarColors.orangeLight, ChapYarColors.orangeDark],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 76, height: 76)
                        .overlay(
                            Image(systemName: "printer.fill")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundStyle(.white)
                        )
                        .shadow(color: ChapYarColors.orangePrimary.opacity(0.35), radius: 16, y: 8)
                }
                Text("چاپ‌یار")
                    .font(.chapYar(24, weight: .heavy))
                    .foregroundStyle(ChapYarColors.orangePrimary)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.0).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

private struct ToastBannerView: View {
    let message: String
    let isError: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : ChapYarColors.orangePrimary)
            Text(message)
                .font(.chapYar(13, weight: .semibold))
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlassCapsule()
        .padding(.horizontal, 20)
    }
}

private struct ServerSettingsSheet: View {
    @EnvironmentObject private var store: ChapYarStore
    @Environment(\.dismiss) private var dismiss
    @State private var draftUrl = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("آدرس سرور ویندوز چاپ‌یار") {
                    TextField("http://10.1.8.2:5150", text: $draftUrl)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                        .font(.chapYar(15))
                }
                Section {
                    Button("ذخیره و اتصال مجدد") {
                        let clean = draftUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                        if clean.hasPrefix("http") {
                            ChapYarHaptics.success()
                            store.serverUrl = clean
                            Task { await store.loadAll() }
                            dismiss()
                        }
                    }
                    .font(.chapYar(15, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(ChapYarColors.orangePrimary)
                }
            }
            .navigationTitle("تنظیمات سرور")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("بستن") { dismiss() }
                        .font(.chapYar(14))
                }
            }
            .onAppear { draftUrl = store.serverUrl }
        }
    }
}
