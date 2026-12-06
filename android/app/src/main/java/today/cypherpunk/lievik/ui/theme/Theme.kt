package today.cypherpunk.lievik.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import today.cypherpunk.lievik.R

/**
 * "Soft Sutnar", the same world as the web (DESIGN.md at the repo root):
 * warm paper and graphite grounds, Jost for headings and numbers, and colours
 * with one job each. The values are the web's remapped Tailwind scales
 * (app/assets/stylesheets/application.tailwind.css), so a change there should
 * be mirrored here. No dynamic colour: the wallpaper must not repaint the brand.
 */
object Palette {
    // Warm neutrals (gray-*)
    val gray50 = Color(0xFFF8F7F4)
    val gray100 = Color(0xFFF1F0EC)
    val gray200 = Color(0xFFE4E2DC)
    val gray300 = Color(0xFFCFCCC4)
    val gray400 = Color(0xFFA6A39C)
    val gray500 = Color(0xFF77756F)
    val gray600 = Color(0xFF5B5A57)
    val gray700 = Color(0xFF3E3F43)
    val gray800 = Color(0xFF2C2D31)
    val gray900 = Color(0xFF202124)
    val gray950 = Color(0xFF17181A)
    val ink = Color(0xFF2D2F33)
    val paper = Color(0xFFF3F2EE)

    // Route blue: links, selection, buttons, active navigation
    val blue50 = Color(0xFFEEF2F7)
    val blue100 = Color(0xFFE0E7F0)
    val blue200 = Color(0xFFC5D2E2)
    val blue300 = Color(0xFFA2B5CD)
    val blue400 = Color(0xFF86A0C0)
    val blue600 = Color(0xFF4A6A91)
    val blue700 = Color(0xFF3D5879)
    val blue900 = Color(0xFF2A3B4F)
    val blue950 = Color(0xFF1C2734)

    // Sage: sent
    val green100 = Color(0xFFE1EBE3)
    val green400 = Color(0xFF8DB394)
    val green600 = Color(0xFF52755B)
    val green900 = Color(0xFF2F3F34)

    // Ochre: not sent yet, waiting
    val yellow100 = Color(0xFFF5EBCC)
    val yellow400 = Color(0xFFDBB862)
    val yellow700 = Color(0xFF7A5D26)
    val yellow900 = Color(0xFF53401F)

    // Clay: errors and destructive actions (and the landing page's one CTA)
    val red100 = Color(0xFFF5E1DA)
    val red400 = Color(0xFFD68A74)
    val red600 = Color(0xFFA8533C)
    val red900 = Color(0xFF5D3227)
}

private val Light = lightColorScheme(
    primary = Palette.blue600,
    onPrimary = Color.White,
    primaryContainer = Palette.blue100,
    onPrimaryContainer = Palette.blue900,
    secondary = Palette.blue700,
    onSecondary = Color.White,
    secondaryContainer = Palette.blue100,
    onSecondaryContainer = Palette.blue900,
    tertiary = Palette.green600,
    onTertiary = Color.White,
    tertiaryContainer = Palette.green100,
    onTertiaryContainer = Palette.green900,
    background = Palette.gray100,
    onBackground = Palette.ink,
    surface = Palette.gray100,
    onSurface = Palette.ink,
    surfaceVariant = Palette.gray200,
    onSurfaceVariant = Palette.gray600,
    surfaceTint = Color.Transparent,
    surfaceBright = Color.White,
    surfaceDim = Palette.gray200,
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color.White,
    surfaceContainer = Palette.gray50,
    surfaceContainerHigh = Palette.gray50,
    surfaceContainerHighest = Palette.gray200,
    inverseSurface = Palette.gray800,
    inverseOnSurface = Palette.gray100,
    inversePrimary = Palette.blue300,
    outline = Palette.gray300,
    outlineVariant = Palette.gray200,
    error = Palette.red600,
    onError = Color.White,
    errorContainer = Palette.red100,
    onErrorContainer = Palette.red900,
    scrim = Color.Black,
)

private val Dark = darkColorScheme(
    primary = Palette.blue400,
    onPrimary = Palette.blue950,
    primaryContainer = Palette.blue900,
    onPrimaryContainer = Palette.blue100,
    secondary = Palette.blue300,
    onSecondary = Palette.blue950,
    secondaryContainer = Palette.blue900,
    onSecondaryContainer = Palette.blue100,
    tertiary = Palette.green400,
    onTertiary = Palette.green900,
    tertiaryContainer = Palette.green900,
    onTertiaryContainer = Palette.green100,
    background = Palette.gray900,
    onBackground = Palette.gray100,
    surface = Palette.gray900,
    onSurface = Palette.gray100,
    surfaceVariant = Palette.gray700,
    onSurfaceVariant = Palette.gray400,
    surfaceTint = Color.Transparent,
    surfaceBright = Palette.gray800,
    surfaceDim = Palette.gray950,
    surfaceContainerLowest = Palette.gray950,
    surfaceContainerLow = Palette.gray800,
    surfaceContainer = Palette.gray950,
    surfaceContainerHigh = Palette.gray800,
    surfaceContainerHighest = Palette.gray700,
    inverseSurface = Palette.gray100,
    inverseOnSurface = Palette.gray900,
    inversePrimary = Palette.blue600,
    outline = Palette.gray700,
    outlineVariant = Palette.gray800,
    error = Palette.red400,
    onError = Palette.red900,
    errorContainer = Palette.red900,
    onErrorContainer = Palette.red100,
    scrim = Color.Black,
)

/** Jost for display text, headings and numerals; the system face for reading. */
val Jost = FontFamily(
    Font(R.font.jost_500, FontWeight.Medium),
    Font(R.font.jost_600, FontWeight.SemiBold),
    Font(R.font.jost_700, FontWeight.Bold),
)

private fun Typography.withJostHeadings(): Typography {
    fun TextStyle.jost(weight: FontWeight) = copy(fontFamily = Jost, fontWeight = weight)
    return copy(
        displayLarge = displayLarge.jost(FontWeight.Bold),
        displayMedium = displayMedium.jost(FontWeight.Bold),
        displaySmall = displaySmall.jost(FontWeight.Bold),
        headlineLarge = headlineLarge.jost(FontWeight.SemiBold),
        headlineMedium = headlineMedium.jost(FontWeight.SemiBold),
        headlineSmall = headlineSmall.jost(FontWeight.SemiBold),
        titleLarge = titleLarge.jost(FontWeight.SemiBold).copy(fontSize = 22.sp),
        titleMedium = titleMedium.jost(FontWeight.Medium).copy(fontSize = 17.sp),
    )
}

private val LievikTypography = Typography().withJostHeadings()

/** Flat and quiet: 6 dp for most things, 4 dp for chips, nothing pill-shaped. */
private val LievikShapes = Shapes(
    extraSmall = RoundedCornerShape(4.dp),
    small = RoundedCornerShape(6.dp),
    medium = RoundedCornerShape(8.dp),
    large = RoundedCornerShape(10.dp),
    extraLarge = RoundedCornerShape(14.dp),
)

/** The colours with a fixed meaning, outside Material's roles. */
@Immutable
data class StatusColors(
    val sent: Color,
    val waiting: Color,
    val scoreHighBg: Color,
    val scoreHighFg: Color,
    val scoreMidBg: Color,
    val scoreMidFg: Color,
    val scoreLowBg: Color,
    val scoreLowFg: Color,
)

private val LightStatus = StatusColors(
    sent = Palette.green600,
    waiting = Palette.yellow700,
    scoreHighBg = Palette.blue100, scoreHighFg = Palette.blue900,
    scoreMidBg = Palette.gray200, scoreMidFg = Palette.gray800,
    scoreLowBg = Palette.gray100, scoreLowFg = Palette.gray500,
)

private val DarkStatus = StatusColors(
    sent = Palette.green400,
    waiting = Palette.yellow400,
    scoreHighBg = Palette.blue900, scoreHighFg = Palette.blue100,
    scoreMidBg = Palette.gray700, scoreMidFg = Palette.gray100,
    scoreLowBg = Palette.gray800, scoreLowFg = Palette.gray400,
)

val LocalStatusColors = staticCompositionLocalOf { LightStatus }

@Composable
fun LievikTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    androidx.compose.runtime.CompositionLocalProvider(LocalStatusColors provides if (dark) DarkStatus else LightStatus) {
        MaterialTheme(
            colorScheme = if (dark) Dark else Light,
            typography = LievikTypography,
            shapes = LievikShapes,
            content = content,
        )
    }
}

object LievikColors {
    val status: StatusColors
        @Composable get() = LocalStatusColors.current
}

/** Relevance chip colours, as on the web: 80+ a blue tint, 50–79 neutral, below that muted. */
@Composable
fun relevanceColors(score: Int): Pair<Color, Color> {
    val s = LievikColors.status
    return when {
        score >= 80 -> s.scoreHighBg to s.scoreHighFg
        score >= 50 -> s.scoreMidBg to s.scoreMidFg
        else -> s.scoreLowBg to s.scoreLowFg
    }
}

/** Cards are flat: a white (dark: graphite) panel with a hairline, no shadow. */
@Composable
fun flatCardColors() = androidx.compose.material3.CardDefaults.cardColors(
    containerColor = MaterialTheme.colorScheme.surfaceContainerLow,
    contentColor = MaterialTheme.colorScheme.onSurface,
)

@Composable
fun flatCardBorder() = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)
