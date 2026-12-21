package ir.chapyar.platform

import android.content.Context
import ir.chapyar.model.PickedFile

object AndroidBridgeHost {
    var appContext: Context? = null
    var filePickerLauncher: ((onResult: (List<PickedFile>) -> Unit) -> Unit)? = null
}

actual object PlatformStorage {
    private const val PREFS = "chapyar_prefs"

    actual fun getString(key: String): String? =
        AndroidBridgeHost.appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)?.getString(key, null)

    actual fun putString(key: String, value: String) {
        AndroidBridgeHost.appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            ?.edit()?.putString(key, value)?.apply()
    }

    actual fun remove(key: String) {
        AndroidBridgeHost.appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            ?.edit()?.remove(key)?.apply()
    }
}

actual fun defaultServerUrl(): String = "http://10.1.8.2:5150"

actual fun pickMultipleFiles(onFilesPicked: (List<PickedFile>) -> Unit) {
    AndroidBridgeHost.filePickerLauncher?.invoke(onFilesPicked)
}
