package ir.chapyar.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import chapyarkmp.composeapp.generated.resources.Res
import chapyarkmp.composeapp.generated.resources.app_bold
import chapyarkmp.composeapp.generated.resources.app_regular
import org.jetbrains.compose.resources.Font

val OrangePrimary = Color(0xFFF97316)
val OrangeDark = Color(0xFFEA580C)
val OrangeSoftLight = Color(0xFFFFEDD5)
val OrangeSoftDark = Color(0xFF432512)

private val LightColors = lightColorScheme(
    primary = OrangePrimary,
    onPrimary = Color.White,
    primaryContainer = OrangeSoftLight,
    onPrimaryContainer = OrangeDark,
    background = Color(0xFFF1F5F9),
    onBackground = Color(0xFF0F172A),
    surface = Color.White,
    onSurface = Color(0xFF0F172A),
    surfaceVariant = Color(0xFFF8FAFC),
    onSurfaceVariant = Color(0xFF64748B),
    outline = Color(0xFFE2E8F0)
)

private val DarkColors = darkColorScheme(
    primary = Color(0xFFFB923C),
    onPrimary = Color(0xFF0F172A),
    primaryContainer = OrangeSoftDark,
    onPrimaryContainer = Color(0xFFFDBA74),
    background = Color(0xFF0F172A),
    onBackground = Color(0xFFF8FAFC),
    surface = Color(0xFF1E293B),
    onSurface = Color(0xFFF8FAFC),
    surfaceVariant = Color(0xFF172033),
    onSurfaceVariant = Color(0xFF94A3B8),
    outline = Color(0xFF334155)
)

@Composable
fun ChapYarTheme(
    darkTheme: Boolean,
    content: @Composable () -> Unit
) {
    val persianFont = FontFamily(
        Font(Res.font.app_regular, FontWeight.Normal),
        Font(Res.font.app_regular, FontWeight.Medium),
        Font(Res.font.app_bold, FontWeight.SemiBold),
        Font(Res.font.app_bold, FontWeight.Bold),
        Font(Res.font.app_bold, FontWeight.ExtraBold)
    )

    val base = Typography()
    val persianTypography = Typography(
        displayLarge = base.displayLarge.copy(fontFamily = persianFont),
        displayMedium = base.displayMedium.copy(fontFamily = persianFont),
        displaySmall = base.displaySmall.copy(fontFamily = persianFont),
        headlineLarge = base.headlineLarge.copy(fontFamily = persianFont),
        headlineMedium = base.headlineMedium.copy(fontFamily = persianFont),
        headlineSmall = base.headlineSmall.copy(fontFamily = persianFont),
        titleLarge = base.titleLarge.copy(fontFamily = persianFont),
        titleMedium = base.titleMedium.copy(fontFamily = persianFont),
        titleSmall = base.titleSmall.copy(fontFamily = persianFont),
        bodyLarge = base.bodyLarge.copy(fontFamily = persianFont),
        bodyMedium = base.bodyMedium.copy(fontFamily = persianFont),
        bodySmall = base.bodySmall.copy(fontFamily = persianFont),
        labelLarge = base.labelLarge.copy(fontFamily = persianFont),
        labelMedium = base.labelMedium.copy(fontFamily = persianFont),
        labelSmall = base.labelSmall.copy(fontFamily = persianFont)
    )

    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
        MaterialTheme(
            colorScheme = if (darkTheme) DarkColors else LightColors,
            typography = persianTypography,
            content = content
        )
    }
}
