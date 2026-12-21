package ir.chapyar

import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import ir.chapyar.ui.ChapYarApp

fun main() = application {
    Window(
        onCloseRequest = ::exitApplication,
        title = "چاپ‌یار | سرور پرینتر تحت شبکه",
        state = rememberWindowState(width = 480.dp, height = 820.dp)
    ) {
        ChapYarApp()
    }
}
