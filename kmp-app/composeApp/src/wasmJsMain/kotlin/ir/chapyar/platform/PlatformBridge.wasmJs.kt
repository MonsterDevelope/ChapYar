package ir.chapyar.platform

import ir.chapyar.model.PickedFile
import kotlinx.browser.document
import kotlinx.browser.window
import org.khronos.webgl.ArrayBuffer
import org.khronos.webgl.Int8Array
import org.khronos.webgl.get
import org.w3c.dom.HTMLInputElement
import org.w3c.files.FileReader

actual object PlatformStorage {
    actual fun getString(key: String): String? = window.localStorage.getItem(key)

    actual fun putString(key: String, value: String) {
        window.localStorage.setItem(key, value)
    }

    actual fun remove(key: String) {
        window.localStorage.removeItem(key)
    }
}

actual fun defaultServerUrl(): String {
    val origin = window.location.origin
    return if (origin.contains(":5150")) origin else "http://localhost:5150"
}

actual fun pickMultipleFiles(onFilesPicked: (List<PickedFile>) -> Unit) {
    val input = document.createElement("input") as HTMLInputElement
    input.type = "file"
    input.multiple = true
    input.onchange = {
        val fileList = input.files
        if (fileList != null && fileList.length > 0) {
            val total = fileList.length
            val collected = mutableListOf<PickedFile>()
            var remaining = total

            for (i in 0 until total) {
                val f = fileList.item(i)
                if (f == null) {
                    remaining--
                    continue
                }
                val reader = FileReader()
                reader.onload = {
                    val buf = reader.result as? ArrayBuffer
                    if (buf != null) {
                        val int8 = Int8Array(buf)
                        val bytes = ByteArray(int8.length) { idx -> int8[idx] }
                        collected.add(
                            PickedFile(
                                name = f.name,
                                bytes = bytes,
                                mimeType = f.type.ifBlank { "application/octet-stream" }
                            )
                        )
                    }
                    remaining--
                    if (remaining == 0 && collected.isNotEmpty()) {
                        onFilesPicked(collected)
                    }
                }
                reader.readAsArrayBuffer(f)
            }
        }
    }
    input.click()
}
