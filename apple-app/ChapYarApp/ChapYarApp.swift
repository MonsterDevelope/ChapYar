import SwiftUI
import UniformTypeIdentifiers

enum ChapYarTab: String, CaseIterable, Identifiable {
    case queue = "صف چاپ"
    case print = "ارسال چاپ"
    case printers = "پرینترها"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .queue: return "list.bullet.rectangle.portrait"
        case .print: return "printer.fill"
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
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task {
                            await store.consumeSharedInbox()
                            await store.loadPrinters(silent: true)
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

    @Namespace private var tabNamespace
    @State private var activeTab: ChapYarTab = .print
    @State private var showServerSheet = false
    @State private var showSplash = true

    var body: some View {
        ZStack {
            // Subtle ambient background for Liquid Glass translucency
            LinearGradient(
                colors: currentScheme == .dark
                    ? [Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.11, green: 0.09, blue: 0.08)]
                    : [Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 1.0, green: 0.96, blue: 0.92)],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
            .ignoresSafeArea()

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
        .task {
            // 1. Start background server/printer check & shared inbox immediately without blocking UI
            Task {
                await store.consumeSharedInbox()
                await store.loadAll()
            }

            // 2. Dismiss splash quickly (~0.3s) so app never hangs on startup
            try? await Task.sleep(nanoseconds: 300_000_000)
            withAnimation(.easeOut(duration: 0.28)) {
                showSplash = false
            }
        }
    }

    // MARK: - iPhone Layout (Full Orange Header + Animated Floating Liquid Glass Capsule)
    private var iPhoneLayout: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                orangeHeaderBar
                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaPadding(.bottom, 82)
            }

            floatingLiquidGlassCapsuleNav
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
        }
    }

    // MARK: - iPad Layout (Adaptive Sidebar + Wide Glass Canvas)
    private var iPadLayout: some View {
        NavigationSplitView {
            List(ChapYarTab.allCases, selection: Binding(
                get: { activeTab },
                set: { if let val = $0 { activeTab = val } }
            )) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .navigationTitle("چاپ‌یار")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    HStack {
                        Button {
                            showServerSheet = true
                        } label: {
                            Label("سرور", systemImage: "network")
                        }
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                store.setThemeOverride(currentScheme == .dark ? .light : .dark, osScheme: currentScheme)
                            }
                        } label: {
                            Image(systemName: currentScheme == .dark ? "sun.max.fill" : "moon.fill")
                        }
                    }
                }
            }
        } detail: {
            tabContent
                .navigationTitle(activeTab.rawValue)
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    // Full vibrant orange header extending cleanly into status bar safe area
    private var orangeHeaderBar: some View {
        HStack {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 38, height: 38)
                    .overlay(
                        Image(systemName: "printer.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text("چاپ‌یار")
                        .font(.chapYar(20, weight: .heavy))
                        .foregroundStyle(.white)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(connectionDotColor)
                            .frame(width: 7, height: 7)
                        Text(connectionText)
                            .font(.chapYar(11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.9))
                    }
                }
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    showServerSheet = true
                } label: {
                    Image(systemName: "network")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.2), in: Circle())
                }

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        store.setThemeOverride(currentScheme == .dark ? .light : .dark, osScheme: currentScheme)
                    }
                } label: {
                    Image(systemName: currentScheme == .dark ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.2), in: Circle())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            LinearGradient(
                colors: [ChapYarColors.orangeLight, ChapYarColors.orangePrimary, ChapYarColors.orangeDark],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
            .ignoresSafeArea(edges: .top)
        )
        .shadow(color: ChapYarColors.orangeDark.opacity(0.28), radius: 10, x: 0, y: 4)
    }

    private var connectionDotColor: Color {
        switch store.isServerConnected {
        case true: return Color(red: 0.52, green: 0.98, blue: 0.62)
        case false: return Color(red: 1.0, green: 0.85, blue: 0.35)
        case nil: return Color.white.opacity(0.75)
        }
    }

    private var connectionText: String {
        switch store.isServerConnected {
        case true: return "\(store.enabledPrinters.count) پرینتر متصل"
        case false: return "عدم اتصال به سرور"
        case nil: return "در حال بررسی..."
        }
    }

    private var floatingLiquidGlassCapsuleNav: some View {
        HStack(spacing: 4) {
            ForEach(ChapYarTab.allCases) { tab in
                let selected = activeTab == tab
                Button {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.72, blendDuration: 0.15)) {
                        activeTab = tab
                    }
                    if tab == .queue { Task { await store.loadJobs(silent: true) } }
                    if tab == .printers { Task { await store.loadPrinters(silent: true) } }
                } label: {
                    ZStack {
                        if selected {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [ChapYarColors.orangeLight, ChapYarColors.orangePrimary],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                                .shadow(color: ChapYarColors.orangePrimary.opacity(0.35), radius: 8, x: 0, y: 4)
                        }

                        VStack(spacing: 3) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 16, weight: selected ? .bold : .medium))
                                .scaleEffect(selected ? 1.08 : 1.0)
                            Text(tab.rawValue)
                                .font(.chapYar(11, weight: selected ? .bold : .medium))
                        }
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(selected ? .white : .secondary)
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .frame(maxWidth: 380)
        .liquidGlassCapsule(interactive: true)
    }

    @ViewBuilder
    private var tabContent: some View {
        Group {
            switch activeTab {
            case .print:
                PrintScreenView(onPrinted: {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.75)) {
                        activeTab = .queue
                    }
                })
            case .queue:
                QueueScreenView()
            case .printers:
                PrintersScreenView()
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.985)))
        .id(activeTab)
    }
}

private struct SplashOverlayView: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color(UIColor.systemBackground).ignoresSafeArea()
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
                }
                Section {
                    Button("ذخیره و اتصال مجدد") {
                        let clean = draftUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                        if clean.hasPrefix("http") {
                            store.serverUrl = clean
                            Task { await store.loadAll() }
                            dismiss()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(ChapYarColors.orangePrimary)
                    .fontWeight(.bold)
                }
            }
            .navigationTitle("تنظیمات سرور")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("بستن") { dismiss() }
                }
            }
            .onAppear { draftUrl = store.serverUrl }
        }
    }
}
