import Foundation
import SwiftUI

@MainActor
final class ChapYarStore: ObservableObject {
    @Published var printers: [RegisteredPrinter] = []
    @Published var jobs: [PrintJob] = []
    @Published var uploadedFiles: [UploadInspectResponse] = []
    @Published var activePreviewFileId: String? = nil
    @Published var previewPdfCache: [String: Data] = [:]

    @Published var loadingPrinters = false
    @Published var loadingJobs = false
    @Published var uploading = false
    @Published var submitting = false
    @Published var customPageRange = ""
    @Published var isServerConnected: Bool? = nil // nil = checking, true = online, false = offline
    @Published var toastMessage: String? = nil
    @Published var isErrorToast = false

    @Published var serverUrl: String = AppGroupConfig.serverUrl {
        didSet {
            AppGroupConfig.serverUrl = serverUrl
        }
    }

    @Published var themeOverride: ColorScheme? = {
        switch AppGroupConfig.sharedDefaults.string(forKey: AppGroupConfig.themeOverrideKey) {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }()

    @Published var settings: SavedPrintSettings = {
        if let data = UserDefaults.standard.data(forKey: AppGroupConfig.settingsKey),
           let decoded = try? JSONDecoder().decode(SavedPrintSettings.self, from: data) {
            return decoded
        }
        return SavedPrintSettings()
    }() {
        didSet {
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: AppGroupConfig.settingsKey)
            }
        }
    }

    private let api = ChapYarApiClient()
    private var previousJobStatuses: [String: String] = [:]
    private var hasLoadedJobsOnce = false

    var enabledPrinters: [RegisteredPrinter] {
        printers.filter { $0.isEnabled }
    }

    var selectedPrinter: RegisteredPrinter? {
        enabledPrinters.first { $0.id == settings.printerId } ?? enabledPrinters.first
    }

    var activePreviewFile: UploadInspectResponse? {
        uploadedFiles.first { $0.fileId == activePreviewFileId } ?? uploadedFiles.first
    }

    var activeJobsCount: Int {
        jobs.filter { $0.status == "Queued" || $0.status == "Converting" || $0.status == "Printing" }.count
    }

    var totalPagesReadyRaw: Int {
        uploadedFiles.reduce(0) { $0 + $1.pageCount }
    }

    var totalSheetsToPrint: Int {
        totalPagesReadyRaw * max(1, settings.copies)
    }

    var totalJobsToday: Int {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        return jobs.filter { $0.createdAt.hasPrefix(today) }.count
    }

    struct CategoryStat: Identifiable {
        let id: String
        let label: String
        let count: Int
        let ratio: Double
    }

    var categoryStats: [CategoryStat] {
        guard !jobs.isEmpty else { return [] }
        let order: [(key: String, label: String)] = [
            ("PDF", "PDF"),
            ("Office", "آفیس"),
            ("Image", "تصویر"),
            ("CAD", "AutoCAD"),
            ("Text", "متن")
        ]
        var counts: [String: Int] = [:]
        for job in jobs {
            counts[job.detectedCategory, default: 0] += 1
        }
        let maxCount = max(1, counts.values.max() ?? 1)
        return order.compactMap { item in
            let c = counts[item.key] ?? 0
            guard c > 0 else { return nil }
            return CategoryStat(id: item.key, label: item.label, count: c, ratio: Double(c) / Double(maxCount))
        }
    }

    struct DailyJobPoint: Identifiable {
        let id: String
        let label: String
        let count: Int
    }

    var last7DaysPoints: [DailyJobPoint] {
        let cal = Calendar(identifier: .gregorian)
        let keyFmt = DateFormatter()
        keyFmt.calendar = cal
        keyFmt.locale = Locale(identifier: "en_US_POSIX")
        keyFmt.dateFormat = "yyyy-MM-dd"

        let labelFmt = DateFormatter()
        labelFmt.calendar = Calendar(identifier: .persian)
        labelFmt.locale = Locale(identifier: "fa_IR")
        labelFmt.dateFormat = "MM/dd"

        var bucket: [String: Int] = [:]
        for job in jobs {
            let prefix = String(job.createdAt.prefix(10))
            bucket[prefix, default: 0] += 1
        }

        let today = Date()
        return (0..<7).reversed().compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = keyFmt.string(from: day)
            return DailyJobPoint(id: key, label: labelFmt.string(from: day), count: bucket[key] ?? 0)
        }
    }

    func setThemeOverride(_ next: ColorScheme?, osScheme: ColorScheme) {
        if next == osScheme {
            themeOverride = nil
            AppGroupConfig.sharedDefaults.removeObject(forKey: AppGroupConfig.themeOverrideKey)
        } else {
            themeOverride = next
            if let next {
                AppGroupConfig.sharedDefaults.set(next == .dark ? "dark" : "light", forKey: AppGroupConfig.themeOverrideKey)
            }
        }
    }

    func showToast(_ msg: String, isError: Bool = false) {
        toastMessage = msg
        isErrorToast = isError
    }

    func loadAll() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadPrinters(silent: true) }
            group.addTask { await self.loadJobs(silent: true) }
        }
    }

    func loadPrinters(silent: Bool = false) async {
        loadingPrinters = true
        defer { loadingPrinters = false }
        do {
            let list = try await api.getPrinters(onlyEnabled: false)
            printers = list
            isServerConnected = true
            if settings.printerId == nil || !enabledPrinters.contains(where: { $0.id == settings.printerId }) {
                if let def = enabledPrinters.first(where: { $0.isDefault }) ?? enabledPrinters.first {
                    settings.printerId = def.id
                    settings.paperSize = def.defaultPaperSize
                }
            }
        } catch {
            isServerConnected = false
            if !silent {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func loadJobs(silent: Bool = false) async {
        loadingJobs = true
        defer { loadingJobs = false }
        do {
            let fetched = try await api.getJobs()

            // Trigger haptic feedback for every job that newly enters Printing / Completed / Failed
            if hasLoadedJobsOnce {
                var printingCount = 0
                var completedCount = 0
                var failedCount = 0

                for job in fetched {
                    let prev = previousJobStatuses[job.id]
                    if prev != job.status {
                        switch job.status {
                        case "Printing":
                            printingCount += 1
                        case "Completed":
                            if prev == "Printing" || prev == "Queued" || prev == "Converting" {
                                completedCount += 1
                            }
                        case "Failed":
                            if prev != nil {
                                failedCount += 1
                            }
                        default:
                            break
                        }
                    }
                }

                if printingCount > 0 {
                    for idx in 0..<min(printingCount, 5) {
                        if idx > 0 {
                            try? await Task.sleep(nanoseconds: 140_000_000)
                        }
                        ChapYarHaptics.medium()
                    }
                }
                if completedCount > 0 {
                    ChapYarHaptics.success()
                }
                if failedCount > 0 {
                    ChapYarHaptics.warning()
                }
            }

            previousJobStatuses = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0.status) })
            hasLoadedJobsOnce = true
            jobs = fetched
            isServerConnected = true
        } catch {
            if !silent {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    func syncPrinters() async {
        do {
            let res = try await api.syncPrinters()
            showToast(res.message)
            await loadPrinters()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func testPrinter(_ printer: RegisteredPrinter) async {
        do {
            let res = try await api.testPrinter(id: printer.id)
            showToast(res.message)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func deletePrinter(_ printer: RegisteredPrinter) async {
        do {
            try await api.deletePrinter(id: printer.id)
            printers.removeAll { $0.id == printer.id }
            showToast("پرینتر حذف شد")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func uploadFiles(_ files: [LocalPickedFile]) async {
        guard !files.isEmpty else { return }
        uploading = true
        defer { uploading = false }

        do {
            let results = try await api.uploadFilesBatch(files)
            var added = 0
            for item in results {
                if item.success, let file = item.file {
                    if !uploadedFiles.contains(where: { $0.fileId == file.fileId }) {
                        uploadedFiles.append(file)
                        if activePreviewFileId == nil {
                            activePreviewFileId = file.fileId
                        }
                        added += 1
                    }
                } else if let err = item.error {
                    showToast("خطا در \(item.fileName): \(err)", isError: true)
                }
            }

            if added > 0 {
                ChapYarHaptics.success()
                showToast("\(added) فایل آماده چاپ شد")
                if let active = activePreviewFile {
                    await loadPreviewIfNeeded(for: active)
                }
            }
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func loadPreviewIfNeeded(for file: UploadInspectResponse) async {
        guard file.previewAvailable, previewPdfCache[file.fileId] == nil else { return }
        if let data = try? await api.fetchPreviewPdfData(previewUrlPath: file.previewUrl) {
            previewPdfCache[file.fileId] = data
        }
    }

    func removeFile(_ fileId: String) {
        uploadedFiles.removeAll { $0.fileId == fileId }
        previewPdfCache.removeValue(forKey: fileId)
        if activePreviewFileId == fileId {
            activePreviewFileId = uploadedFiles.first?.fileId
        }
    }

    func clearFiles() {
        uploadedFiles.removeAll()
        previewPdfCache.removeAll()
        activePreviewFileId = nil
    }

    func consumeSharedInbox() async {
        let incoming = AppGroupConfig.consumeInboxFiles()
        if !incoming.isEmpty {
            await uploadFiles(incoming)
        }
    }

    func importExternalFileURLs(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        uploading = true
        let picked: [LocalPickedFile] = await Task.detached(priority: .userInitiated) {
            var collected: [LocalPickedFile] = []
            let fm = FileManager.default
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer {
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }

                var fileData = try? Data(contentsOf: url)
                if fileData == nil || fileData?.isEmpty == true {
                    var coordError: NSError?
                    NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordError) { coordURL in
                        fileData = try? Data(contentsOf: coordURL)
                    }
                }

                if let data = fileData, !data.isEmpty {
                    collected.append(LocalPickedFile(name: url.lastPathComponent, data: data, mimeType: "application/octet-stream"))
                }

                // Clean up staged temp files or Documents/Inbox copies
                if url.path.contains("/ChapYarPicked/") {
                    try? fm.removeItem(at: url.deletingLastPathComponent())
                } else if url.path.contains("/Documents/Inbox/") {
                    try? fm.removeItem(at: url)
                }
            }
            return collected
        }.value

        if picked.isEmpty {
            uploading = false
            ChapYarHaptics.warning()
            showToast("فایل انتخاب‌شده قابل خواندن نیست یا خالی است.", isError: true)
            return
        }

        await uploadFiles(picked)
    }

    var canSubmitPrint: Bool {
        selectedPrinter != nil && !uploadedFiles.isEmpty && !uploading && !submitting
    }

    func submitPrint() async -> Bool {
        await submitPrint(pageRange: customPageRange)
    }

    func submitPrint(pageRange: String) async -> Bool {
        guard let printer = selectedPrinter, !uploadedFiles.isEmpty else { return false }
        submitting = true
        defer { submitting = false }

        do {
            let created = try await api.createBatchJobs(
                CreateBatchPrintJobsRequest(
                    fileIds: uploadedFiles.map(\.fileId),
                    printerId: printer.id,
                    copies: settings.copies,
                    pageRange: pageRange.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : pageRange.trimmingCharacters(in: .whitespacesAndNewlines),
                    orientation: settings.orientation,
                    paperSize: settings.paperSize,
                    colorMode: printer.supportsColor ? settings.colorMode : "Grayscale",
                    duplexMode: printer.supportsDuplex ? settings.duplexMode : "Simplex",
                    scaleMode: settings.scaleMode,
                    flipMode: settings.flipMode
                )
            )
            ChapYarHaptics.success()
            showToast("\(created.count) فایل به صف چاپ ارسال شد")
            clearFiles()
            await loadJobs()
            return true
        } catch {
            showToast(error.localizedDescription, isError: true)
            return false
        }
    }

    func reprintJob(_ job: PrintJob) async {
        do {
            _ = try await api.reprintJob(id: job.id)
            showToast("دوباره به صف چاپ ارسال شد")
            await loadJobs()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func cancelJob(_ job: PrintJob) async {
        do {
            try await api.cancelJob(id: job.id)
            await loadJobs()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func deleteJob(_ job: PrintJob) async {
        do {
            try await api.deleteJob(id: job.id)
            jobs.removeAll { $0.id == job.id }
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }
}
