package ir.chapyar.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ir.chapyar.api.ChapYarApi
import ir.chapyar.model.*
import ir.chapyar.platform.PlatformStorage
import ir.chapyar.platform.defaultServerUrl
import ir.chapyar.platform.pickMultipleFiles
import kotlinx.coroutines.launch
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

enum class AppTab(val label: String, val icon: ImageVector) {
    Queue("صف چاپ", Icons.Rounded.ListAlt),
    Print("ارسال چاپ", Icons.Rounded.Print),
    Printers("پرینترها", Icons.Rounded.Dns)
}

@Composable
fun ChapYarApp(
    incomingSharedFiles: List<PickedFile> = emptyList(),
    onSharedFilesConsumed: () -> Unit = {}
) {
    val osDark = isSystemInDarkTheme()
    var darkOverride by remember {
        mutableStateOf(
            when (PlatformStorage.getString("chapyar_theme")) {
                "dark" -> true
                "light" -> false
                else -> null
            }
        )
    }
    val isDark = darkOverride ?: osDark

    var serverUrl by remember {
        mutableStateOf(PlatformStorage.getString("chapyar_server_url") ?: defaultServerUrl())
    }
    var showServerDialog by remember { mutableStateOf(false) }

    val api = remember { ChapYarApi { serverUrl } }
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }

    var activeTab by remember { mutableStateOf(AppTab.Print) }

    // Shared app state
    var printers by remember { mutableStateOf<List<RegisteredPrinter>>(emptyList()) }
    var jobs by remember { mutableStateOf<List<PrintJob>>(emptyList()) }
    var uploadedFiles by remember { mutableStateOf<List<UploadInspectResponse>>(emptyList()) }
    var uploading by remember { mutableStateOf(false) }
    var submitting by remember { mutableStateOf(false) }
    var loadingData by remember { mutableStateOf(false) }

    // Saved print settings
    val json = remember { Json { ignoreUnknownKeys = true } }
    var settings by remember {
        mutableStateOf(
            try {
                PlatformStorage.getString("chapyar_settings")
                    ?.let { json.decodeFromString<SavedPrintSettings>(it) }
                    ?: SavedPrintSettings()
            } catch (_: Exception) {
                SavedPrintSettings()
            }
        )
    }

    fun updateSettings(newSettings: SavedPrintSettings) {
        settings = newSettings
        try {
            PlatformStorage.putString("chapyar_settings", json.encodeToString(newSettings))
        } catch (_: Exception) {
        }
    }

    fun notify(msg: String) {
        scope.launch { snackbarHostState.showSnackbar(msg) }
    }

    fun refreshPrinters() {
        scope.launch {
            loadingData = true
            try {
                val list = api.getPrinters(onlyEnabled = false)
                printers = list
                val enabled = list.filter { it.isEnabled }
                if (settings.printerId == null || enabled.none { it.id == settings.printerId }) {
                    val def = enabled.firstOrNull { it.isDefault } ?: enabled.firstOrNull()
                    if (def != null) updateSettings(settings.copy(printerId = def.id))
                }
            } catch (e: Exception) {
                notify(e.message ?: "خطا در ارتباط با سرور")
            } finally {
                loadingData = false
            }
        }
    }

    fun refreshJobs() {
        scope.launch {
            loadingData = true
            try {
                jobs = api.getJobs()
            } catch (e: Exception) {
                notify(e.message ?: "خطا در دریافت صف چاپ")
            } finally {
                loadingData = false
            }
        }
    }

    fun uploadPickedFiles(files: List<PickedFile>) {
        if (files.isEmpty()) return
        scope.launch {
            uploading = true
            try {
                val results = api.uploadFilesBatch(files)
                val added = results.mapNotNull { if (it.success) it.file else null }
                val errors = results.filter { !it.success }
                if (added.isNotEmpty()) {
                    uploadedFiles = uploadedFiles + added
                    notify("${added.size} فایل آماده چاپ شد")
                }
                errors.firstOrNull()?.let { notify("خطا در ${it.fileName}: ${it.error}") }
            } catch (e: Exception) {
                notify(e.message ?: "خطا در آپلود فایل")
            } finally {
                uploading = false
            }
        }
    }

    LaunchedEffect(serverUrl) {
        refreshPrinters()
        refreshJobs()
    }

    // Handle files shared from WhatsApp / Telegram / Gallery on Android
    LaunchedEffect(incomingSharedFiles) {
        if (incomingSharedFiles.isNotEmpty()) {
            activeTab = AppTab.Print
            uploadPickedFiles(incomingSharedFiles)
            onSharedFilesConsumed()
        }
    }

    ChapYarTheme(darkTheme = isDark) {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbarHostState) },
            containerColor = MaterialTheme.colorScheme.background,
            topBar = {
                ChapYarTopBar(
                    isDark = isDark,
                    onToggleTheme = {
                        val next = !isDark
                        darkOverride = if (next == osDark) {
                            PlatformStorage.remove("chapyar_theme")
                            null
                        } else {
                            PlatformStorage.putString("chapyar_theme", if (next) "dark" else "light")
                            next
                        }
                    },
                    onOpenServerSettings = { showServerDialog = true }
                )
            },
            bottomBar = {
                FloatingCapsuleNavBar(
                    activeTab = activeTab,
                    onSelect = { tab ->
                        activeTab = tab
                        if (tab == AppTab.Queue) refreshJobs()
                        if (tab == AppTab.Printers) refreshPrinters()
                    }
                )
            }
        ) { innerPadding ->
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding)
            ) {
                when (activeTab) {
                    AppTab.Print -> PrintScreen(
                        printers = printers.filter { it.isEnabled },
                        uploadedFiles = uploadedFiles,
                        uploading = uploading,
                        submitting = submitting,
                        settings = settings,
                        isDark = isDark,
                        onSettingsChange = ::updateSettings,
                        onPickFiles = { pickMultipleFiles(::uploadPickedFiles) },
                        onRemoveFile = { id -> uploadedFiles = uploadedFiles.filterNot { it.fileId == id } },
                        onClearFiles = { uploadedFiles = emptyList() },
                        onSubmitPrint = { pageRange ->
                            val printerId = settings.printerId ?: return@PrintScreen
                            scope.launch {
                                submitting = true
                                try {
                                    val created = api.createBatchJobs(
                                        CreateBatchPrintJobsRequest(
                                            fileIds = uploadedFiles.map { it.fileId },
                                            printerId = printerId,
                                            copies = settings.copies,
                                            pageRange = pageRange.ifBlank { null },
                                            orientation = settings.orientation,
                                            paperSize = settings.paperSize,
                                            colorMode = settings.colorMode,
                                            duplexMode = settings.duplexMode,
                                            scaleMode = settings.scaleMode,
                                            flipMode = settings.flipMode
                                        )
                                    )
                                    notify("${created.size} فایل به صف چاپ ارسال شد")
                                    uploadedFiles = emptyList()
                                    activeTab = AppTab.Queue
                                    refreshJobs()
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا در ارسال چاپ")
                                } finally {
                                    submitting = false
                                }
                            }
                        }
                    )

                    AppTab.Queue -> QueueScreen(
                        jobs = jobs,
                        loading = loadingData,
                        onRefresh = ::refreshJobs,
                        onReprint = { job ->
                            scope.launch {
                                try {
                                    api.reprintJob(job.id)
                                    notify("دوباره به صف چاپ ارسال شد")
                                    refreshJobs()
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا")
                                }
                            }
                        },
                        onCancel = { job ->
                            scope.launch {
                                try {
                                    api.cancelJob(job.id)
                                    refreshJobs()
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا")
                                }
                            }
                        },
                        onDelete = { job ->
                            scope.launch {
                                try {
                                    api.deleteJob(job.id)
                                    jobs = jobs.filterNot { it.id == job.id }
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا")
                                }
                            }
                        }
                    )

                    AppTab.Printers -> PrintersScreen(
                        printers = printers,
                        loading = loadingData,
                        onRefresh = ::refreshPrinters,
                        onSync = {
                            scope.launch {
                                try {
                                    val res = api.syncPrinters()
                                    notify(res.message)
                                    refreshPrinters()
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا در همگام‌سازی")
                                }
                            }
                        },
                        onTestPrint = { p ->
                            scope.launch {
                                try {
                                    val res = api.testPrinter(p.id)
                                    notify(res.message)
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا در تست پرینت")
                                }
                            }
                        },
                        onDelete = { p ->
                            scope.launch {
                                try {
                                    api.deletePrinter(p.id)
                                    refreshPrinters()
                                } catch (e: Exception) {
                                    notify(e.message ?: "خطا در حذف")
                                }
                            }
                        }
                    )
                }
            }
        }

        if (showServerDialog) {
            var tempUrl by remember { mutableStateOf(serverUrl) }
            AlertDialog(
                onDismissRequest = { showServerDialog = false },
                title = { Text("آدرس سرور چاپ‌یار", fontWeight = FontWeight.Bold) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            "آدرس سرور ویندوز چاپ‌یار در شبکه را وارد کنید:",
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        OutlinedTextField(
                            value = tempUrl,
                            onValueChange = { tempUrl = it },
                            singleLine = true,
                            placeholder = { Text("http://10.1.8.2:5150") },
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                },
                confirmButton = {
                    Button(
                        shape = CircleShape,
                        onClick = {
                            val clean = tempUrl.trim().trimEnd('/')
                            if (clean.startsWith("http")) {
                                serverUrl = clean
                                PlatformStorage.putString("chapyar_server_url", clean)
                                showServerDialog = false
                            }
                        }
                    ) { Text("ذخیره") }
                },
                dismissButton = {
                    TextButton(onClick = { showServerDialog = false }) { Text("انصراف") }
                }
            )
        }
    }
}

@Composable
private fun ChapYarTopBar(
    isDark: Boolean,
    onToggleTheme: () -> Unit,
    onOpenServerSettings: () -> Unit
) {
    val bg = if (isDark) Color(0xFF1A2234) else Color(0xFFFFF7ED)
    Surface(
        color = bg,
        tonalElevation = 2.dp,
        shadowElevation = 2.dp
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(OrangePrimary),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.Print, contentDescription = null, tint = Color.White)
                }
                Text(
                    "چاپ‌یار",
                    fontWeight = FontWeight.ExtraBold,
                    fontSize = 19.sp,
                    color = OrangePrimary
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilledTonalIconButton(onClick = onOpenServerSettings) {
                    Icon(Icons.Rounded.SettingsEthernet, contentDescription = "آدرس سرور")
                }
                FilledTonalIconButton(onClick = onToggleTheme) {
                    Icon(
                        if (isDark) Icons.Rounded.LightMode else Icons.Rounded.DarkMode,
                        contentDescription = "تغییر تم",
                        tint = OrangePrimary
                    )
                }
            }
        }
    }
}

@Composable
private fun FloatingCapsuleNavBar(
    activeTab: AppTab,
    onSelect: (AppTab) -> Unit
) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = 20.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center
    ) {
        Surface(
            shape = CircleShape,
            color = MaterialTheme.colorScheme.surface.copy(alpha = 0.92f),
            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline),
            shadowElevation = 8.dp,
            modifier = Modifier.widthIn(max = 400.dp).fillMaxWidth()
        ) {
            Row(
                modifier = Modifier.padding(6.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                AppTab.entries.forEach { tab ->
                    val selected = tab == activeTab
                    val bgColor = if (selected) OrangePrimary else Color.Transparent
                    val contentColor = if (selected) Color.White else MaterialTheme.colorScheme.onSurfaceVariant
                    Column(
                        modifier = Modifier
                            .weight(if (tab == AppTab.Print) 1.2f else 1f)
                            .clip(CircleShape)
                            .background(bgColor)
                            .clickable { onSelect(tab) }
                            .padding(vertical = 8.dp, horizontal = 6.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(2.dp)
                    ) {
                        Icon(tab.icon, contentDescription = tab.label, tint = contentColor, modifier = Modifier.size(20.dp))
                        Text(tab.label, color = contentColor, fontSize = 11.sp, fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium)
                    }
                }
            }
        }
    }
}

@Composable
private fun PrintScreen(
    printers: List<RegisteredPrinter>,
    uploadedFiles: List<UploadInspectResponse>,
    uploading: Boolean,
    submitting: Boolean,
    settings: SavedPrintSettings,
    isDark: Boolean,
    onSettingsChange: (SavedPrintSettings) -> Unit,
    onPickFiles: () -> Unit,
    onRemoveFile: (String) -> Unit,
    onClearFiles: () -> Unit,
    onSubmitPrint: (String) -> Unit
) {
    var settingsOpen by remember { mutableStateOf(false) }
    var customPageRange by remember { mutableStateOf("") }
    var printerDropdownOpen by remember { mutableStateOf(false) }

    val selectedPrinter = printers.firstOrNull { it.id == settings.printerId } ?: printers.firstOrNull()

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        // 1. Compact File Selection Card
        item {
            Card(
                shape = RoundedCornerShape(18.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Icon(Icons.Rounded.UploadFile, contentDescription = null, tint = OrangePrimary)
                            Text("۱. انتخاب فایل‌ها", fontWeight = FontWeight.Bold, color = OrangePrimary)
                        }
                        if (uploadedFiles.isNotEmpty()) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                OutlinedButton(shape = CircleShape, onClick = onPickFiles, contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp)) {
                                    Text("افزودن", fontSize = 12.sp)
                                }
                                TextButton(onClick = onClearFiles) {
                                    Text("پاک کردن", fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                                }
                            }
                        }
                    }

                    if (uploading) {
                        LinearProgressIndicator(modifier = Modifier.fillMaxWidth().clip(CircleShape), color = OrangePrimary)
                    }

                    if (uploadedFiles.isEmpty()) {
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = MaterialTheme.colorScheme.background,
                            border = BorderStroke(1.5.dp, MaterialTheme.colorScheme.outline),
                            modifier = Modifier.fillMaxWidth().clickable { onPickFiles() }
                        ) {
                            Column(
                                modifier = Modifier.padding(vertical = 22.dp, horizontal = 12.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(Icons.Rounded.CloudUpload, contentDescription = null, tint = OrangePrimary, modifier = Modifier.size(34.dp))
                                Text("یک یا چند فایل را انتخاب کنید", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text(
                                    "PDF • Word / Excel / PowerPoint • AutoCAD • تصاویر • TXT",
                                    fontSize = 11.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    } else {
                        uploadedFiles.forEach { file ->
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = MaterialTheme.colorScheme.background
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(file.fileName, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 13.sp)
                                        Text("${file.detectedCategory} • ${file.pageCount} صفحه", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                    IconButton(onClick = { onRemoveFile(file.fileId) }) {
                                        Icon(Icons.Rounded.Close, contentDescription = "حذف", tint = MaterialTheme.colorScheme.error)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // 2. Collapsible Print Settings Card
        item {
            Card(
                shape = RoundedCornerShape(18.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
            ) {
                Column(modifier = Modifier.padding(14.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth().clickable { settingsOpen = !settingsOpen },
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(Icons.Rounded.Tune, contentDescription = null, tint = OrangePrimary)
                                Text("۲. تنظیمات چاپ", fontWeight = FontWeight.Bold, color = OrangePrimary)
                            }
                            Text(
                                "${selectedPrinter?.displayName ?: "بدون پرینتر"} • ${settings.copies} نسخه • ${settings.paperSize} • ${if (settings.colorMode == "Grayscale") "سیاه‌وسفید" else "رنگی"}",
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        Icon(
                            if (settingsOpen) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown,
                            contentDescription = null,
                            tint = OrangePrimary
                        )
                    }

                    AnimatedVisibility(
                        visible = settingsOpen,
                        enter = expandVertically() + fadeIn(),
                        exit = shrinkVertically() + fadeOut()
                    ) {
                        Column(
                            modifier = Modifier.padding(top = 14.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            HorizontalDivider()

                            // Printer selector
                            Box {
                                OutlinedButton(
                                    onClick = { printerDropdownOpen = true },
                                    shape = CircleShape,
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Icon(Icons.Rounded.Print, contentDescription = null)
                                    Spacer(Modifier.width(8.dp))
                                    Text(selectedPrinter?.displayName ?: "انتخاب پرینتر", modifier = Modifier.weight(1f))
                                    Icon(Icons.Rounded.ArrowDropDown, contentDescription = null)
                                }
                                DropdownMenu(
                                    expanded = printerDropdownOpen,
                                    onDismissRequest = { printerDropdownOpen = false }
                                ) {
                                    printers.forEach { p ->
                                        DropdownMenuItem(
                                            text = { Text("${p.displayName} (${p.liveStatus})") },
                                            onClick = {
                                                onSettingsChange(settings.copy(printerId = p.id))
                                                printerDropdownOpen = false
                                            }
                                        )
                                    }
                                }
                            }

                            // Copies
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text("تعداد نسخه‌ها", fontWeight = FontWeight.Medium)
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    FilledTonalIconButton(onClick = { if (settings.copies > 1) onSettingsChange(settings.copy(copies = settings.copies - 1)) }) {
                                        Icon(Icons.Rounded.Remove, contentDescription = null)
                                    }
                                    Text("${settings.copies}", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                                    FilledTonalIconButton(onClick = { onSettingsChange(settings.copy(copies = settings.copies + 1)) }) {
                                        Icon(Icons.Rounded.Add, contentDescription = null)
                                    }
                                }
                            }

                            // Page range
                            OutlinedTextField(
                                value = customPageRange,
                                onValueChange = { customPageRange = it },
                                label = { Text("محدوده صفحات (خالی = همه)") },
                                placeholder = { Text("1-3, 5") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth()
                            )

                            OptionChipRow(
                                title = "جهت چاپ",
                                options = listOf("Auto" to "خودکار", "Portrait" to "عمودی", "Landscape" to "افقی"),
                                selected = settings.orientation,
                                onSelect = { onSettingsChange(settings.copy(orientation = it)) }
                            )

                            OptionChipRow(
                                title = "حالت رنگ",
                                options = listOf("Color" to "رنگی", "Grayscale" to "سیاه‌وسفید"),
                                selected = settings.colorMode,
                                onSelect = { onSettingsChange(settings.copy(colorMode = it)) }
                            )

                            OptionChipRow(
                                title = "چاپ دورو",
                                options = listOf("Simplex" to "یک‌رو", "LongEdge" to "دورو کتابی", "ShortEdge" to "دورو تقویمی"),
                                selected = settings.duplexMode,
                                onSelect = { onSettingsChange(settings.copy(duplexMode = it)) }
                            )

                            OptionChipRow(
                                title = "وارونه‌سازی (Flip)",
                                options = listOf("None" to "عادی", "Horizontal" to "آینه‌ای", "Vertical" to "برعکس", "Both" to "۱۸۰°"),
                                selected = settings.flipMode,
                                onSelect = { onSettingsChange(settings.copy(flipMode = it)) }
                            )
                        }
                    }
                }
            }
        }

        // 3. High-contrast Print CTA Button (Black in Light Mode, White in Dark Mode)
        item {
            val btnBg = if (isDark) Color.White else Color(0xFF0F172A)
            val btnFg = if (isDark) Color(0xFF0F172A) else Color.White
            Button(
                onClick = { onSubmitPrint(customPageRange) },
                enabled = uploadedFiles.isNotEmpty() && selectedPrinter != null && !uploading && !submitting,
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(containerColor = btnBg, contentColor = btnFg),
                modifier = Modifier.fillMaxWidth().height(54.dp)
            ) {
                if (submitting) {
                    CircularProgressIndicator(modifier = Modifier.size(20.dp), color = btnFg, strokeWidth = 2.dp)
                } else {
                    Icon(Icons.Rounded.Print, contentDescription = null)
                    Spacer(Modifier.width(8.dp))
                    Text(
                        if (uploadedFiles.size > 1) "ارسال ${uploadedFiles.size} فایل به پرینتر" else "ارسال به پرینتر",
                        fontWeight = FontWeight.Bold,
                        fontSize = 15.sp
                    )
                }
            }
        }
    }
}

@Composable
private fun OptionChipRow(
    title: String,
    options: List<Pair<String, String>>,
    selected: String,
    onSelect: (String) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            items(options) { (value, label) ->
                FilterChip(
                    selected = selected == value,
                    onClick = { onSelect(value) },
                    label = { Text(label, fontSize = 12.sp) },
                    shape = CircleShape
                )
            }
        }
    }
}

@Composable
private fun QueueScreen(
    jobs: List<PrintJob>,
    loading: Boolean,
    onRefresh: () -> Unit,
    onReprint: (PrintJob) -> Unit,
    onCancel: (PrintJob) -> Unit,
    onDelete: (PrintJob) -> Unit
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("صف چاپ و تاریخچه", fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
                OutlinedButton(onClick = onRefresh, shape = CircleShape) {
                    Icon(Icons.Rounded.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("بروزرسانی")
                }
            }
        }

        if (loading) {
            item { LinearProgressIndicator(modifier = Modifier.fillMaxWidth(), color = OrangePrimary) }
        }

        if (!loading && jobs.isEmpty()) {
            item {
                Text("هیچ کار چاپی ثبت نشده است.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }

        items(jobs, key = { it.id }) { job ->
            Card(
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
            ) {
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(job.originalFileName, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                        AssistChip(onClick = {}, label = { Text(job.status, fontSize = 11.sp) }, shape = CircleShape)
                    }
                    Text(
                        "${job.printerDisplayName} • ${job.copies} نسخه • ${job.paperSize} • IP: ${job.submittedBy ?: "-"}",
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    if (!job.errorMessage.isNullOrBlank()) {
                        Text(job.errorMessage, color = MaterialTheme.colorScheme.error, fontSize = 12.sp)
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = { onReprint(job) }, shape = CircleShape) { Text("چاپ مجدد", fontSize = 12.sp) }
                        if (job.status in listOf("Queued", "Converting")) {
                            OutlinedButton(onClick = { onCancel(job) }, shape = CircleShape) { Text("لغو", fontSize = 12.sp) }
                        }
                        TextButton(onClick = { onDelete(job) }) { Text("حذف", fontSize = 12.sp, color = MaterialTheme.colorScheme.error) }
                    }
                }
            }
        }
    }
}

@Composable
private fun PrintersScreen(
    printers: List<RegisteredPrinter>,
    loading: Boolean,
    onRefresh: () -> Unit,
    onSync: () -> Unit,
    onTestPrint: (RegisteredPrinter) -> Unit,
    onDelete: (RegisteredPrinter) -> Unit
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("مدیریت پرینترها", fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Button(onClick = onSync, shape = CircleShape) { Text("همگام‌سازی", fontSize = 12.sp) }
                    IconButton(onClick = onRefresh) { Icon(Icons.Rounded.Refresh, contentDescription = null) }
                }
            }
        }

        if (loading) {
            item { LinearProgressIndicator(modifier = Modifier.fillMaxWidth(), color = OrangePrimary) }
        }

        items(printers, key = { it.id }) { p ->
            Card(
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
            ) {
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(p.displayName, fontWeight = FontWeight.Bold)
                        Text(p.liveStatus, fontSize = 12.sp, color = if (p.isOffline) MaterialTheme.colorScheme.error else OrangePrimary)
                    }
                    Text(p.systemName, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = { onTestPrint(p) }, shape = CircleShape) { Text("تست پرینت", fontSize = 12.sp) }
                        TextButton(onClick = { onDelete(p) }) { Text("حذف", fontSize = 12.sp, color = MaterialTheme.colorScheme.error) }
                    }
                }
            }
        }
    }
}
