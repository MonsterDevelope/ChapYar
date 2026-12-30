import Foundation

enum ChapYarApiError: LocalizedError {
    case invalidUrl
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidUrl: return "آدرس سرور نامعتبر است."
        case .serverError(let msg): return msg
        }
    }
}

final class ChapYarApiClient {
    private let session: URLSession
    private let uploadSession: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 4
        config.timeoutIntervalForResource = 15
        self.session = URLSession(configuration: config)

        let uploadConfig = URLSessionConfiguration.default
        uploadConfig.timeoutIntervalForRequest = 60
        uploadConfig.timeoutIntervalForResource = 180
        self.uploadSession = URLSession(configuration: uploadConfig)
    }

    private func makeUrl(_ path: String) throws -> URL {
        let base = AppGroupConfig.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + path) else {
            throw ChapYarApiError.invalidUrl
        }
        return url
    }

    private func perform<T: Decodable>(_ request: URLRequest, as type: T.Type, useUploadSession: Bool = false) async throws -> T {
        let activeSession = useUploadSession ? uploadSession : session
        let (data, response) = try await activeSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ChapYarApiError.serverError("پاسخ نامعتبر از سرور")
        }
        guard (200...299).contains(http.statusCode) else {
            if let err = try? decoder.decode(ApiErrorResponse.self, from: data), let msg = err.message {
                throw ChapYarApiError.serverError(msg)
            }
            throw ChapYarApiError.serverError("خطای سرور (\(http.statusCode))")
        }
        return try decoder.decode(T.self, from: data)
    }

    func getPrinters(onlyEnabled: Bool = false) async throws -> [RegisteredPrinter] {
        let url = try makeUrl("/api/printers?onlyEnabled=\(onlyEnabled)")
        return try await perform(URLRequest(url: url), as: [RegisteredPrinter].self)
    }

    func syncPrinters() async throws -> SyncPrintersResponse {
        var req = URLRequest(url: try makeUrl("/api/printers/sync"))
        req.httpMethod = "POST"
        return try await perform(req, as: SyncPrintersResponse.self)
    }

    func testPrinter(id: Int) async throws -> MessageResponse {
        var req = URLRequest(url: try makeUrl("/api/printers/\(id)/test"))
        req.httpMethod = "POST"
        return try await perform(req, as: MessageResponse.self)
    }

    func deletePrinter(id: Int) async throws {
        var req = URLRequest(url: try makeUrl("/api/printers/\(id)"))
        req.httpMethod = "DELETE"
        let (_, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ChapYarApiError.serverError("حذف پرینتر ناموفق بود (\(http.statusCode))")
        }
    }

    func uploadFilesBatch(_ files: [LocalPickedFile]) async throws -> [BatchUploadItemResult] {
        let url = try makeUrl("/api/files/upload-batch")
        let boundary = "ChapYarBoundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        for file in files {
            let safeName = file.name.replacingOccurrences(of: "\"", with: "_")
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"files\"; filename=\"\(safeName)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(file.mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(file.data)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body

        return try await perform(req, as: [BatchUploadItemResult].self, useUploadSession: true)
    }

    func fetchPreviewPdfData(previewUrlPath: String) async throws -> Data {
        let url = try makeUrl(previewUrlPath)
        let (data, response) = try await uploadSession.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw ChapYarApiError.serverError("خطا در دریافت پیش‌نمایش PDF")
        }
        return data
    }

    func createBatchJobs(_ payload: CreateBatchPrintJobsRequest) async throws -> [PrintJob] {
        var req = URLRequest(url: try makeUrl("/api/jobs/batch"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(payload)
        return try await perform(req, as: [PrintJob].self)
    }

    func getJobs() async throws -> [PrintJob] {
        let url = try makeUrl("/api/jobs")
        return try await perform(URLRequest(url: url), as: [PrintJob].self)
    }

    func reprintJob(id: String) async throws -> PrintJob {
        var req = URLRequest(url: try makeUrl("/api/jobs/\(id)/reprint"))
        req.httpMethod = "POST"
        return try await perform(req, as: PrintJob.self)
    }

    func cancelJob(id: String) async throws {
        var req = URLRequest(url: try makeUrl("/api/jobs/\(id)/cancel"))
        req.httpMethod = "POST"
        let (_, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ChapYarApiError.serverError("لغو چاپ ناموفق بود")
        }
    }

    func deleteJob(id: String) async throws {
        var req = URLRequest(url: try makeUrl("/api/jobs/\(id)"))
        req.httpMethod = "DELETE"
        let (_, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw ChapYarApiError.serverError("حذف رکورد ناموفق بود")
        }
    }
}
