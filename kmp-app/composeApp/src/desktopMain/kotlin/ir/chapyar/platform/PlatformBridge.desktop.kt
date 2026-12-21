package ir.chapyar.platform

import ir.chapyar.model.PickedFile
import java.nio.file.Files
import java.util.prefs.Preferences
import javax.swing.JFileChooser
import javax.swing.SwingUtilities

actual object PlatformStorage {
    private val prefs = Preferences.userRoot().node("ir/chapyar/desktop")

    actual fun getString(key: String): String? = prefs.get(key, null)

    actual fun putString(key: String, value: String) {
        prefs.put(key, value)
    }

    actual fun remove(key: String) {
        prefs.remove(key)
    }
}

actual fun defaultServerUrl(): String = "http://localhost:5150"

actual fun pickMultipleFiles(onFilesPicked: (List<PickedFile>) -> Unit) {
    SwingUtilities.invokeLater {
        val chooser = JFileChooser().apply {
            isMultiSelectionEnabled = true
            dialogTitle = "انتخاب فایل برای چاپ در چاپ‌یار"
        }
        val result = chooser.showOpenDialog(null)
        if (result == JFileChooser.APPROVE_OPTION) {
            val picked = chooser.selectedFiles.mapNotNull { file ->
                try {
                    val mime = Files.probeContentType(file.toPath()) ?: "application/octet-stream"
                    PickedFile(file.name, file.readBytes(), mime)
                } catch (_: Exception) {
                    null
                }
            }
            if (picked.isNotEmpty()) onFilesPicked(picked)
        }
    }
}
