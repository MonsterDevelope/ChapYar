package ir.chapyar.platform

import ir.chapyar.model.PickedFile
import platform.Foundation.NSUserDefaults

object IosBridgeHost {
    var filePickerLauncher: ((onResult: (List<PickedFile>) -> Unit) -> Unit)? = null
}

actual object PlatformStorage {
    private val defaults = NSUserDefaults.standardUserDefaults

    actual fun getString(key: String): String? = defaults.stringForKey(key)

    actual fun putString(key: String, value: String) {
        defaults.setObject(value, forKey = key)
    }

    actual fun remove(key: String) {
        defaults.removeObjectForKey(key)
    }
}

actual fun defaultServerUrl(): String = "http://10.1.8.2:5150"

actual fun pickMultipleFiles(onFilesPicked: (List<PickedFile>) -> Unit) {
    IosBridgeHost.filePickerLauncher?.invoke(onFilesPicked)
}
