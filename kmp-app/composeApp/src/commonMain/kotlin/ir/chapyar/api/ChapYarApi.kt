package ir.chapyar.api

import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.request.delete
import io.ktor.client.request.forms.MultiPartFormDataContent
import io.ktor.client.request.forms.formData
import io.ktor.client.request.get
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.Headers
import io.ktor.http.HttpHeaders
import io.ktor.http.contentType
import io.ktor.http.isSuccess
import io.ktor.serialization.kotlinx.json.json
import ir.chapyar.model.BatchUploadItemResult
import ir.chapyar.model.CreateBatchPrintJobsRequest
import ir.chapyar.model.MessageResponse
import ir.chapyar.model.PickedFile
import ir.chapyar.model.PrintJob
import ir.chapyar.model.RegisteredPrinter
import ir.chapyar.model.SyncPrintersResponse
import kotlinx.serialization.json.Json

class ChapYarApi(private var baseUrlProvider: () -> String) {
    private val jsonFormat = Json {
        ignoreUnknownKeys = true
        isLenient = true
        coerceInputValues = true
    }

    private val client = HttpClient {
        install(ContentNegotiation) {
            json(jsonFormat)
        }
    }

    private fun url(path: String): String =
        baseUrlProvider().trimEnd('/') + path

    suspend fun getPrinters(onlyEnabled: Boolean = false): List<RegisteredPrinter> {
        val resp = client.get(url("/api/printers?onlyEnabled=$onlyEnabled"))
        if (!resp.status.isSuccess()) throw Exception("خطا در دریافت لیست پرینترها (${resp.status.value})")
        return resp.body()
    }

    suspend fun syncPrinters(): SyncPrintersResponse {
        val resp = client.post(url("/api/printers/sync"))
        if (!resp.status.isSuccess()) throw Exception("خطا در همگام‌سازی پرینترها")
        return resp.body()
    }

    suspend fun testPrinter(id: Int): MessageResponse {
        val resp = client.post(url("/api/printers/$id/test"))
        if (!resp.status.isSuccess()) throw Exception("خطا در ارسال صفحه آزمایشی")
        return resp.body()
    }

    suspend fun deletePrinter(id: Int) {
        val resp = client.delete(url("/api/printers/$id"))
        if (!resp.status.isSuccess()) throw Exception("خطا در حذف پرینتر")
    }

    suspend fun uploadFilesBatch(files: List<PickedFile>): List<BatchUploadItemResult> {
        val resp = client.post(url("/api/files/upload-batch")) {
            setBody(
                MultiPartFormDataContent(
                    formData {
                        files.forEach { file ->
                            append(
                                key = "files",
                                value = file.bytes,
                                headers = Headers.build {
                                    append(HttpHeaders.ContentType, file.mimeType)
                                    append(
                                        HttpHeaders.ContentDisposition,
                                        "filename=\"${file.name.replace("\"", "_")}\""
                                    )
                                }
                            )
                        }
                    }
                )
            )
        }
        if (!resp.status.isSuccess()) {
            val txt = resp.bodyAsText()
            throw Exception("خطا در آپلود فایل‌ها: $txt")
        }
        return resp.body()
    }

    suspend fun createBatchJobs(req: CreateBatchPrintJobsRequest): List<PrintJob> {
        val resp = client.post(url("/api/jobs/batch")) {
            contentType(ContentType.Application.Json)
            setBody(req)
        }
        if (!resp.status.isSuccess()) throw Exception("خطا در ارسال چاپ (${resp.status.value})")
        return resp.body()
    }

    suspend fun getJobs(): List<PrintJob> {
        val resp = client.get(url("/api/jobs"))
        if (!resp.status.isSuccess()) throw Exception("خطا در دریافت صف چاپ")
        return resp.body()
    }

    suspend fun reprintJob(id: String): PrintJob {
        val resp = client.post(url("/api/jobs/$id/reprint"))
        if (!resp.status.isSuccess()) throw Exception("خطا در چاپ مجدد")
        return resp.body()
    }

    suspend fun cancelJob(id: String) {
        val resp = client.post(url("/api/jobs/$id/cancel"))
        if (!resp.status.isSuccess()) throw Exception("خطا در لغو چاپ")
    }

    suspend fun deleteJob(id: String) {
        val resp = client.delete(url("/api/jobs/$id"))
        if (!resp.status.isSuccess()) throw Exception("خطا در حذف رکورد")
    }
}
