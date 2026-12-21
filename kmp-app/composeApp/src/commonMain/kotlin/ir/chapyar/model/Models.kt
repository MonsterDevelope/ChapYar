package ir.chapyar.model

import kotlinx.serialization.Serializable

@Serializable
data class RegisteredPrinter(
    val id: Int,
    val systemName: String,
    val displayName: String,
    val description: String? = null,
    val location: String? = null,
    val isDefault: Boolean = false,
    val isEnabled: Boolean = true,
    val supportsColor: Boolean = false,
    val supportsDuplex: Boolean = false,
    val defaultPaperSize: String = "A4",
    val liveStatus: String = "آماده",
    val isOffline: Boolean = false,
    val paperSizes: List<String> = listOf("A4", "A5", "A3", "Letter")
)

@Serializable
data class SystemPrinter(
    val systemName: String,
    val driverName: String = "",
    val portName: String = "",
    val status: String = "آماده",
    val isOffline: Boolean = false,
    val isDefaultOnWindows: Boolean = false,
    val isRegistered: Boolean = false,
    val supportsColor: Boolean = false,
    val supportsDuplex: Boolean = false,
    val paperSizes: List<String> = listOf("A4")
)

@Serializable
data class UploadInspectResponse(
    val fileId: String,
    val fileName: String,
    val detectedCategory: String,
    val contentType: String = "",
    val fileSizeBytes: Long = 0,
    val pageCount: Int = 1,
    val previewAvailable: Boolean = false,
    val previewUrl: String = ""
)

@Serializable
data class BatchUploadItemResult(
    val fileName: String,
    val success: Boolean,
    val file: UploadInspectResponse? = null,
    val error: String? = null
)

@Serializable
data class CreateBatchPrintJobsRequest(
    val fileIds: List<String>,
    val printerId: Int,
    val copies: Int = 1,
    val pageRange: String? = null,
    val orientation: String = "Auto",
    val paperSize: String = "A4",
    val colorMode: String = "Color",
    val duplexMode: String = "Simplex",
    val scaleMode: String = "Fit",
    val flipMode: String = "None"
)

@Serializable
data class PrintJob(
    val id: String,
    val printerId: Int = 0,
    val printerDisplayName: String = "",
    val originalFileName: String = "",
    val detectedCategory: String = "",
    val totalPages: Int? = null,
    val copies: Int = 1,
    val pageRange: String? = null,
    val orientation: String = "Auto",
    val paperSize: String = "A4",
    val colorMode: String = "Color",
    val duplexMode: String = "Simplex",
    val flipMode: String = "None",
    val status: String = "Queued",
    val errorMessage: String? = null,
    val submittedBy: String? = null,
    val createdAt: String = ""
)

@Serializable
data class SyncPrintersResponse(
    val added: Int = 0,
    val message: String = ""
)

@Serializable
data class MessageResponse(
    val message: String = ""
)

@Serializable
data class SavedPrintSettings(
    val printerId: Int? = null,
    val copies: Int = 1,
    val orientation: String = "Auto",
    val paperSize: String = "A4",
    val colorMode: String = "Color",
    val duplexMode: String = "Simplex",
    val scaleMode: String = "Fit",
    val flipMode: String = "None"
)

data class PickedFile(
    val name: String,
    val bytes: ByteArray,
    val mimeType: String = "application/octet-stream"
) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is PickedFile) return false
        return name == other.name && bytes.contentEquals(other.bytes)
    }

    override fun hashCode(): Int = 31 * name.hashCode() + bytes.contentHashCode()
}
