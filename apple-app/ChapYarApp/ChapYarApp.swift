import SwiftUI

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
            try? await Task.sleep(nanoseconds: 300_000_000)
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

private struct AppNavigationChromeModifier: ViewModifier {
    let title: String
    @ObservedObject var store: ChapYarStore
    let currentScheme: ColorScheme
    let onOpenServer: () -> Void

    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: currentScheme == .dark
                        ? [Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.11, green: 0.09, blue: 0.08)]
                        : [Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 1.0, green: 0.96, blue: 0.92)],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
                .ignoresSafeArea()
            )
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(
                LinearGradient(
                    colors: [ChapYarColors.orangeLight, ChapYarColors.orangePrimary, ChapYarColors.orangeDark],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                ),
                for: .navigationBar
            )
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(connectionDotColor)
                            .frame(width: 8, height: 8)
                        Text(connectionText)
                            .font(.chapYar(11, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onOpenServer) {
                        Image(systemName: "network")
                            .foregroundStyle(.white)
                    }
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            store.setThemeOverride(currentScheme == .dark ? .light : .dark, osScheme: currentScheme)
                        }
                    } label: {
                        Image(systemName: currentScheme == .dark ? "sun.max.fill" : "moon.fill")
                            .foregroundStyle(.white)
                    }
                }
            }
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
        case true: return "\(store.enabledPrinters.count) پرینتر"
        case false: return "آفلاین"
        case nil: return "..."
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
