import SwiftUI

enum ChapYarTab: String, CaseIterable, Identifiable {
    case print = "ارسال چاپ"
    case queue = "صف چاپ"
    case printers = "پرینترها"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .print: return "printer.fill"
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
    @Environment(\.colorScheme) private var currentScheme

    @State private var activeTab: ChapYarTab = .print
    @State private var showServerSheet = false
    @State private var showSplash = true

    var body: some View {
        ZStack {
            nativeTabView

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
            Task {
                await store.consumeSharedInbox()
                await store.loadAll()
            }
            try? await Task.sleep(nanoseconds: 280_000_000)
            withAnimation(.easeOut(duration: 0.25)) {
                showSplash = false
            }
        }
    }

    @ViewBuilder
    private var nativeTabView: some View {
        let tabs = TabView(selection: $activeTab) {
            NavigationStack {
                PrintScreenView(onPrinted: {
                    withAnimation { activeTab = .queue }
                })
                .appNavigationChrome(
                    title: "چاپ‌یار",
                    store: store,
                    currentScheme: currentScheme,
                    onOpenServer: { showServerSheet = true }
                )
            }
            .tabItem {
                Label(ChapYarTab.print.rawValue, systemImage: ChapYarTab.print.icon)
            }
            .tag(ChapYarTab.print)

            NavigationStack {
                QueueScreenView()
                    .appNavigationChrome(
                        title: "صف چاپ",
                        store: store,
                        currentScheme: currentScheme,
                        onOpenServer: { showServerSheet = true }
                    )
            }
            .tabItem {
                Label(ChapYarTab.queue.rawValue, systemImage: ChapYarTab.queue.icon)
            }
            .tag(ChapYarTab.queue)

            NavigationStack {
                PrintersScreenView()
                    .appNavigationChrome(
                        title: "پرینترها",
                        store: store,
                        currentScheme: currentScheme,
                        onOpenServer: { showServerSheet = true }
                    )
            }
            .tabItem {
                Label(ChapYarTab.printers.rawValue, systemImage: ChapYarTab.printers.icon)
            }
            .tag(ChapYarTab.printers)
        }
        .onChange(of: activeTab) { _, tab in
            if tab == .queue { Task { await store.loadJobs(silent: true) } }
            if tab == .printers { Task { await store.loadPrinters(silent: true) } }
        }

        if #available(iOS 18.0, *) {
            tabs.tabViewStyle(.sidebarAdaptable)
        } else {
            tabs
        }
    }
}

/// Official Apple Liquid Glass Navigation Chrome: transparent floating bar over grouped content,
/// letting the system render native Liquid Glass toolbar pills and edge-to-edge scrolling.
private struct AppNavigationChromeModifier: ViewModifier {
    let title: String
    @ObservedObject var store: ChapYarStore
    let currentScheme: ColorScheme
    let onOpenServer: () -> Void

    func body(content: Content) -> some View {
        content
            .background(ChapYarColors.groupedBackground.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onOpenServer) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(connectionDotColor)
                                .frame(width: 7, height: 7)
                            Text(connectionText)
                                .font(.chapYar(12, weight: .semibold))
                        }
                    }
                    .tint(connectionBadgeTint)
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onOpenServer) {
                        Image(systemName: "network")
                    }
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            store.setThemeOverride(currentScheme == .dark ? .light : .dark, osScheme: currentScheme)
                        }
                    } label: {
                        Image(systemName: currentScheme == .dark ? "sun.max.fill" : "moon.fill")
                    }
                }
            }
    }

    private var connectionDotColor: Color {
        switch store.isServerConnected {
        case true: return .green
        case false: return .red
        case nil: return ChapYarColors.orangePrimary
        }
    }

    private var connectionBadgeTint: Color {
        switch store.isServerConnected {
        case true: return .primary
        case false: return .red
        case nil: return ChapYarColors.orangePrimary
        }
    }

    private var connectionText: String {
        switch store.isServerConnected {
        case true: return "\(store.enabledPrinters.count) پرینتر"
        case false: return "عدم اتصال"
        case nil: return "در حال بررسی"
        }
    }
}

private extension View {
    func appNavigationChrome(
        title: String,
        store: ChapYarStore,
        currentScheme: ColorScheme,
        onOpenServer: @escaping () -> Void
    ) -> some View {
        modifier(AppNavigationChromeModifier(title: title, store: store, currentScheme: currentScheme, onOpenServer: onOpenServer))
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
