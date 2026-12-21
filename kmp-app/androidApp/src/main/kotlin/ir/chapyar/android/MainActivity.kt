package ir.chapyar.android

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.mutableStateOf
import ir.chapyar.model.PickedFile
import ir.chapyar.platform.AndroidBridgeHost
import ir.chapyar.ui.ChapYarApp

class MainActivity : ComponentActivity() {
    private var pendingPickerCallback: ((List<PickedFile>) -> Unit)? = null
    private val sharedFilesState = mutableStateOf<List<PickedFile>>(emptyList())

    private val openFilesLauncher =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            val picked = uris.mapNotNull { readUriAsPickedFile(it) }
            if (picked.isNotEmpty()) {
                pendingPickerCallback?.invoke(picked)
            }
            pendingPickerCallback = null
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        AndroidBridgeHost.appContext = applicationContext
        AndroidBridgeHost.filePickerLauncher = { callback ->
            pendingPickerCallback = callback
            openFilesLauncher.launch(arrayOf("*/*"))
        }

        handleShareIntent(intent)

        setContent {
            ChapYarApp(
                incomingSharedFiles = sharedFilesState.value,
                onSharedFilesConsumed = { sharedFilesState.value = emptyList() }
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleShareIntent(intent)
    }

    private fun handleShareIntent(intent: Intent?) {
        if (intent == null) return
        val collected = mutableListOf<PickedFile>()

        when (intent.action) {
            Intent.ACTION_SEND -> {
                val uri = getParcelableExtraCompat(intent, Intent.EXTRA_STREAM, Uri::class.java)
                if (uri != null) {
                    readUriAsPickedFile(uri)?.let { collected.add(it) }
                } else {
                    val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
                    if (!sharedText.isNullOrBlank()) {
                        collected.add(
                            PickedFile(
                                name = "shared-${System.currentTimeMillis()}.txt",
                                bytes = sharedText.toByteArray(Charsets.UTF_8),
                                mimeType = "text/plain"
                            )
                        )
                    }
                }
            }

            Intent.ACTION_SEND_MULTIPLE -> {
                val uris = getParcelableArrayListExtraCompat(intent, Intent.EXTRA_STREAM, Uri::class.java)
                uris?.forEach { uri ->
                    readUriAsPickedFile(uri)?.let { collected.add(it) }
                }
            }
        }

        if (collected.isNotEmpty()) {
            sharedFilesState.value = collected
        }
    }

    private fun readUriAsPickedFile(uri: Uri): PickedFile? {
        return try {
            val mime = contentResolver.getType(uri) ?: "application/octet-stream"
            var name = "file_${System.currentTimeMillis()}"
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx)?.takeIf { it.isNotBlank() }?.let { name = it }
                }
            }
            val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
            PickedFile(name = name, bytes = bytes, mimeType = mime)
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun <T : android.os.Parcelable> getParcelableExtraCompat(intent: Intent, key: String, clazz: Class<T>): T? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(key, clazz)
        } else {
            intent.getParcelableExtra(key)
        }

    @Suppress("DEPRECATION")
    private fun <T : android.os.Parcelable> getParcelableArrayListExtraCompat(intent: Intent, key: String, clazz: Class<T>): ArrayList<T>? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(key, clazz)
        } else {
            intent.getParcelableArrayListExtra(key)
        }
}
