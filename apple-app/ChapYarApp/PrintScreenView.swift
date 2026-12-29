import SwiftUI
import UniformTypeIdentifiers

struct PrintScreenView: View {
    @EnvironmentObject private var store: ChapYarStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var colorScheme

    let onPrinted: () -> Void

    @State private var showFileImporter = false
    @State private var settingsExpanded = false
    @State private var showPreview = true

    var body: some View {
        ScrollView {
            if sizeClass == .regular {
                // iPad side-by-side layout
                HStack(alignment: .top, spacing: 18) {
                    fileSectionCard
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 14) {
                        quickPrinterPill
                        settingsDrawerCard
                        submitPrintButton
                    }
                    .frame(width: 390)
                }
                .padding(20)
            } else {
                // iPhone compact vertical layout
                VStack(spacing: 14) {
                    quickPrinterPill
                    fileSectionCard
                    settingsDrawerCard
                }
                .padding(16)
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                var picked: [LocalPickedFile] = []
                for url in urls {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url), !data.isEmpty {
                        picked.append(LocalPickedFile(name: url.lastPathComponent, data: data, mimeType: "application/octet-stream"))
                    }
                }
                if !picked.isEmpty {
                    Task { await store.uploadFiles(picked) }
                }
            }
        }
    }

    // MARK: - Quick 1-Tap Printer Switch Pill
    private var quickPrinterPill: some View {
        Menu {
            if store.enabledPrinters.isEmpty {
                Text("پرینتر فعالی یافت نشد")
            } else {
                ForEach(store.enabledPrinters) { p in
                    Button {
                        ChapYarHaptics.light()
                        store.settings.printerId = p.id
                        store.settings.paperSize = p.defaultPaperSize
                    } label: {
                        Label(
                            "\(p.displayName) — \(p.liveStatus)",
                            systemImage: p.id == store.selectedPrinter?.id ? "checkmark.circle.fill" : "printer"
                        )
                    }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "printer.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(ChapYarColors.orangePrimary)
                    .frame(width: 32, height: 32)
                    .background(ChapYarColors.orangePrimary.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text("پرینتر مقصد")
                        .font(.chapYar(10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(store.selectedPrinter?.displayName ?? "انتخاب پرینتر...")
                        .font(.chapYar(13.5, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                Spacer()

                if let printer = store.selectedPrinter {
                    Circle()
                        .fill(printer.isOffline ? Color.red : Color.green)
                        .frame(width: 8, height: 8)
                }

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .standardAppleCard(cornerRadius: 16)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 1. File Picker & Native PDFKit Preview
    private var fileSectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("۱. انتخاب فایل‌ها و پیش‌نمایش", systemImage: "doc.badge.plus")
                    .font(.chapYar(15, weight: .bold))
                    .foregroundStyle(ChapYarColors.orangePrimary)
                Spacer()
                if !store.uploadedFiles.isEmpty {
                    Button {
                        ChapYarHaptics.light()
                        showFileImporter = true
                    } label: {
                        Text("افزودن")
                            .font(.chapYar(12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(ChapYarColors.orangePrimary.opacity(0.14), in: Capsule())
                            .foregroundStyle(ChapYarColors.orangePrimary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        ChapYarHaptics.warning()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.clearFiles()
                        }
                    } label: {
                        Text("پاک کردن")
                            .font(.chapYar(12, weight: .semibold))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.uploading {
                VStack(spacing: 8) {
                    ProgressView().tint(ChapYarColors.orangePrimary)
                    Text("در حال شناسایی فایل‌ها و آماده‌سازی پیش‌نمایش...")
                        .font(.chapYar(13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else if store.uploadedFiles.isEmpty {
                Button {
                    ChapYarHaptics.light()
                    showFileImporter = true
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "arrow.up.doc.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(ChapYarColors.orangePrimary)
                        Text("یک یا چند فایل را انتخاب کنید")
                            .font(.chapYar(14, weight: .bold))
                            .foregroundStyle(.primary)
                        Text("PDF • آفیس • AutoCAD • عکس (HEIC/JPG/PNG) • TXT")
                            .font(.chapYar(11))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                            .foregroundStyle(ChapYarColors.orangePrimary.opacity(0.45))
                    )
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 8) {
                    ForEach(store.uploadedFiles) { file in
                        let isActive = store.activePreviewFile?.fileId == file.fileId
                        HStack(spacing: 10) {
                            Image(systemName: categoryIcon(file.detectedCategory))
                                .foregroundStyle(ChapYarColors.orangePrimary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(file.fileName)
                                    .font(.chapYar(13, weight: .semibold))
                                    .lineLimit(1)
                                Text("\(file.detectedCategory) • \(file.pageCount) صفحه")
                                    .font(.chapYar(11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                ChapYarHaptics.light()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    store.removeFile(file.fileId)
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isActive ? ChapYarColors.orangePrimary.opacity(0.14) : Color.primary.opacity(0.04))
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            ChapYarHaptics.light()
                            store.activePreviewFileId = file.fileId
                            Task { await store.loadPreviewIfNeeded(for: file) }
                        }
                    }
                }

                if let active = store.activePreviewFile, active.previewAvailable {
                    HStack {
                        Button {
                            ChapYarHaptics.light()
                            withAnimation { showPreview.toggle() }
                        } label: {
                            Label(showPreview ? "مخفی کردن پیش‌نمایش" : "نمایش پیش‌نمایش", systemImage: showPreview ? "eye.slash" : "eye")
                                .font(.chapYar(12, weight: .semibold))
                        }
                        Spacer()
                    }
                    .padding(.top, 4)

                    if showPreview {
                        if let pdfData = store.previewPdfCache[active.fileId] {
                            PDFKitPreviewView(data: pdfData)
                                .frame(height: sizeClass == .regular ? 460 : 250)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity, minHeight: 140)
                                .task(id: active.fileId) {
                                    await store.loadPreviewIfNeeded(for: active)
                                }
                        }
                    }
                }
            }
        }
        .padding(16)
        .standardAppleCard(cornerRadius: 20)
    }

    // MARK: - 2. Collapsible Settings Drawer (Collapsed by default, saved in UserDefaults)
    private var settingsDrawerCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                ChapYarHaptics.light()
                withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                    settingsExpanded.toggle()
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("۲. تنظیمات چاپ", systemImage: "slider.horizontal.3")
                            .font(.chapYar(15, weight: .bold))
                            .foregroundStyle(ChapYarColors.orangePrimary)

                        Text("\(store.settings.copies) نسخه • \(store.settings.paperSize) • \(store.settings.colorMode == "Grayscale" ? "سیاه‌وسفید" : "رنگی") • \(store.settings.duplexMode == "Simplex" ? "یک‌رو" : "دورو")")
                            .font(.chapYar(11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ChapYarColors.orangePrimary)
                        .rotationEffect(.degrees(settingsExpanded ? 180 : 0))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            .buttonStyle(.plain)

            if settingsExpanded {
                VStack(alignment: .leading, spacing: 14) {
                    Divider().padding(.top, 12)

                    // Copies
                    Stepper(value: $store.settings.copies, in: 1...200) {
                        Label("تعداد نسخه: \(store.settings.copies)", systemImage: "doc.on.doc")
                            .font(.chapYar(13, weight: .semibold))
                    }

                    // Page Range
                    VStack(alignment: .leading, spacing: 6) {
                        Label("محدوده صفحات (خالی = همه)", systemImage: "text.book.closed")
                            .font(.chapYar(13, weight: .semibold))
                        TextField("1-3, 5", text: $store.customPageRange)
                            .environment(\.layoutDirection, .leftToRight)
                            .font(.chapYar(14))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.primary.opacity(0.05), in: Capsule())
                    }

                    optionPillGroup(
                        title: "جهت چاپ",
                        icon: "rotate.right",
                        selection: $store.settings.orientation,
                        options: [("Auto", "خودکار", "sparkles"), ("Portrait", "عمودی", "rectangle.portrait"), ("Landscape", "افقی", "rectangle")]
                    )

                    optionPillGroup(
                        title: "حالت رنگ",
                        icon: "paintpalette",
                        selection: $store.settings.colorMode,
                        options: [("Color", "رنگی", "paintpalette.fill"), ("Grayscale", "سیاه‌وسفید", "circle.lefthalf.filled")]
                    )

                    optionPillGroup(
                        title: "چاپ دورو",
                        icon: "book",
                        selection: $store.settings.duplexMode,
                        options: [("Simplex", "یک‌رو", "doc"), ("LongEdge", "دورو کتابی", "book.fill"), ("ShortEdge", "دورو تقویمی", "calendar")]
                    )

                    optionPillGroup(
                        title: "وارونه‌سازی (Flip)",
                        icon: "arrow.triangle.2.circlepath",
                        selection: $store.settings.flipMode,
                        options: [("None", "عادی", "checkmark.circle"), ("Horizontal", "آینه‌ای", "arrow.left.and.right"), ("Vertical", "برعکس", "arrow.up.and.down"), ("Both", "۱۸۰°", "arrow.2.circlepath")]
                    )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(16)
        .standardAppleCard(cornerRadius: 20)
    }

    // MARK: - 3. iPad Prominent Print CTA Button
    private var submitPrintButton: some View {
        let disabled = !store.canSubmitPrint
        return Button {
            ChapYarHaptics.medium()
            Task {
                if await store.submitPrint() {
                    onPrinted()
                }
            }
        } label: {
            HStack(spacing: 8) {
                if store.submitting {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "printer.fill")
                    Text(store.uploadedFiles.count > 1 ? "ارسال \(store.uploadedFiles.count) فایل به پرینتر" : "ارسال به پرینتر")
                        .font(.chapYar(15, weight: .bold))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .liquidGlassProminent(tint: ChapYarColors.orangePrimary)
            .foregroundStyle(.white)
            .opacity(disabled ? 0.5 : 1.0)
        }
        .disabled(disabled)
        .buttonStyle(.plain)
    }

    private func optionPillGroup(
        title: String,
        icon: String,
        selection: Binding<String>,
        options: [(value: String, label: String, icon: String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.chapYar(13, weight: .semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(options, id: \.value) { opt in
                        let active = selection.wrappedValue == opt.value
                        Button {
                            ChapYarHaptics.light()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selection.wrappedValue = opt.value
                            }
                        } label: {
                            Label(opt.label, systemImage: opt.icon)
                                .font(.chapYar(12, weight: active ? .bold : .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule().fill(active ? ChapYarColors.orangePrimary : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(active ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func categoryIcon(_ category: String) -> String {
        switch category {
        case "PDF": return "doc.richtext.fill"
        case "Office": return "doc.text.fill"
        case "Image": return "photo.fill"
        case "CAD": return "compass.drawing"
        default: return "doc.plaintext.fill"
        }
    }
}
