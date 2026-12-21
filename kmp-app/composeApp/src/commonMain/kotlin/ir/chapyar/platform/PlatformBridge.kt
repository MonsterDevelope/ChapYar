package ir.chapyar.platform

import ir.chapyar.model.PickedFile

expect object PlatformStorage {
    fun getString(key: String): String?
    fun putString(key: String, value: String)
    fun remove(key: String)
}

expect fun defaultServerUrl(): String

expect fun pickMultipleFiles(onFilesPicked: (List<PickedFile>) -> Unit)
