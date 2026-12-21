package ir.chapyar

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.window.ComposeUIViewController
import ir.chapyar.model.PickedFile
import ir.chapyar.platform.IosBridgeHost
import ir.chapyar.ui.ChapYarApp
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.cinterop.addressOf
import kotlinx.cinterop.usePinned
import platform.Foundation.NSData
import platform.UIKit.UIViewController
import platform.posix.memcpy

object IosSharedFilesBus {
    val pendingFiles = mutableStateOf<List<PickedFile>>(emptyList())

    @OptIn(ExperimentalForeignApi::class)
    fun pushIncomingFile(name: String, data: NSData, mimeType: String) {
        val len = data.length.toInt()
        if (len <= 0) return
        val bytes = ByteArray(len)
        bytes.usePinned { pinned ->
            memcpy(pinned.addressOf(0), data.bytes, data.length)
        }
        pendingFiles.value = pendingFiles.value + PickedFile(name = name, bytes = bytes, mimeType = mimeType)
    }
}

fun MainViewController(
    onRequestFilePicker: ((onFilesPicked: (List<PickedFile>) -> Unit) -> Unit)? = null
): UIViewController {
    IosBridgeHost.filePickerLauncher = onRequestFilePicker
    return ComposeUIViewController {
        ChapYarApp(
            incomingSharedFiles = IosSharedFilesBus.pendingFiles.value,
            onSharedFilesConsumed = { IosSharedFilesBus.pendingFiles.value = emptyList() }
        )
    }
}
