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
    @Environment(\.colorScheme) private var osColorScheme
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
                        Task { await store.consumeSharedInbox() }
                    }
                }
        }
    }
}

struct RootContainerView: View {
    @EnvironmentObject private var store: ChapYarStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var currentScheme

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
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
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
            await store.consumeSharedInbox()
            await store.loadAll()
            try? await Task.sleep(nanoseconds: 450_000_000)
            withAnimation(.easeOut(duration: 0.32)) {
                showSplash = false
            }
        }
    }

    // MARK: - iPhone Layout (Liquid Glass Header + Floating Capsule Nav)
    private var iPhoneLayout: some View {
        VStack(spacing: 0) {
            topHeaderBar
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            floatingCapsuleNav
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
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

    private var topHeaderBar: some View {
        HStack {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [ChapYarColors.orangePrimary, ChapYarColors.orangeDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: "printer.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    )

                Text("چاپ‌یار")
                    .font(.system(size: 19, weight: .heavy))
                    .foregroundStyle(ChapYarColors.orangePrimary)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    showServerSheet = true
                } label: {
                    Image(systemName: "network")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .liquidGlassCapsule()
                }
                .foregroundStyle(.primary)

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        store.setThemeOverride(currentScheme == .dark ? .light : .dark, osScheme: currentScheme)
                    }
                } label: {
                    Image(systemName: currentScheme == .dark ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .liquidGlassCapsule()
                }
                .foregroundStyle(ChapYarColors.orangePrimary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var floatingCapsuleNav: some View {
        HStack(spacing: 6) {
            ForEach(ChapYarTab.allCases) { tab in
                let selected = activeTab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        activeTab = tab
                    }
                    if tab == .queue { Task { await store.loadJobs() } }
                    if tab == .printers { Task { await store.loadPrinters() } }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 17, weight: selected ? .bold : .medium))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: selected ? .bold : .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill(selected ? ChapYarColors.orangePrimary : Color.clear)
                    )
                    .foregroundStyle(selected ? .white : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .frame(maxWidth: 400)
        .liquidGlassCapsule()
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .print:
            PrintScreenView(onPrinted: {
                withAnimation { activeTab = .queue }
            })
        case .queue:
            QueueScreenView()
        case .printers:
            PrintersScreenView()
        }
    }
}

private struct SplashOverlayView: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color(UIColor.systemBackground).ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(ChapYarColors.orangePrimary.opacity(0.35), lineWidth: 2)
                        .frame(width: 94, height: 94)
                        .scaleEffect(pulse ? 1.18 : 0.94)
                        .opacity(pulse ? 0 : 0.9)

                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [ChapYarColors.orangePrimary, ChapYarColors.orangeDark],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 78, height: 78)
                        .overlay(
                            Image(systemName: "printer.fill")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundStyle(.white)
                        )
                        .shadow(color: ChapYarColors.orangePrimary.opacity(0.35), radius: 18, y: 8)
                }
                Text("چاپ‌یار")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(ChapYarColors.orangePrimary)
                ProgressView()
                    .tint(ChapYarColors.orangePrimary)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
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
                .font(.system(size: 13, weight: .semibold))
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
