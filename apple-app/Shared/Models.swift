import Foundation

struct RegisteredPrinter: Codable, Identifiable, Hashable {
    let id: Int
    let systemName: String
    let displayName: String
    let description: String?
    let location: String?
    let isDefault: Bool
    let isEnabled: Bool
    let supportsColor: Bool
    let supportsDuplex: Bool
    let defaultPaperSize: String
    let liveStatus: String
    let isOffline: Bool
    let paperSizes: [String]
}

struct UploadInspectResponse: Codable, Identifiable, Hashable {
    var id: String { fileId }
    let fileId: String
    let fileName: String
    let detectedCategory: String
    let contentType: String
    let fileSizeBytes: Int64
    let pageCount: Int
    let previewAvailable: Bool
    let previewUrl: String
}

struct BatchUploadItemResult: Codable {
    let fileName: String
    let success: Bool
    let file: UploadInspectResponse?
    let error: String?
}

struct CreateBatchPrintJobsRequest: Codable {
    let fileIds: [String]
    let printerId: Int
    let copies: Int
    let pageRange: String?
    let orientation: String
    let paperSize: String
    let colorMode: String
    let duplexMode: String
    let scaleMode: String
    let flipMode: String
}

struct PrintJob: Codable, Identifiable, Hashable {
    let id: String
    let printerId: Int
    let printerDisplayName: String
    let originalFileName: String
    let detectedCategory: String
    let totalPages: Int?
    let copies: Int
    let pageRange: String?
    let orientation: String
    let paperSize: String
    let colorMode: String
    let duplexMode: String
    let flipMode: String?
    let status: String
    let errorMessage: String?
    let submittedBy: String?
    let createdAt: String
}

struct SyncPrintersResponse: Codable {
    let added: Int
    let message: String
}

struct MessageResponse: Codable {
    let message: String
}

struct ApiErrorResponse: Codable {
    let message: String?
}

struct SavedPrintSettings: Codable, Equatable {
    var printerId: Int? = nil
    var copies: Int = 1
    var orientation: String = "Auto"
    var paperSize: String = "A4"
    var colorMode: String = "Color"
    var duplexMode: String = "Simplex"
    var scaleMode: String = "Fit"
    var flipMode: String = "None"
}

struct LocalPickedFile: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let data: Data
    let mimeType: String
}
