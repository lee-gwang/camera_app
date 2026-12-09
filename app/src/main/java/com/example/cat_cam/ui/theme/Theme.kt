package com.example.cat_cam.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable

private val TossLightScheme = lightColorScheme(
    primary = TossBlue,
    onPrimary = TossWhite,
    primaryContainer = TossBlueSoft,
    onPrimaryContainer = TossBlueText,
    secondary = TossInk700,
    onSecondary = TossWhite,
    secondaryContainer = TossTileGray,
    onSecondaryContainer = TossInk700,
    background = TossPageBg,
    onBackground = TossInk900,
    surface = TossWhite,
    onSurface = TossInk900,
    surfaceVariant = TossTileGray,
    onSurfaceVariant = TossInk500,
    outline = TossInk300,
    outlineVariant = TossBorder,
    error = TossRed,
    onError = TossWhite,
)

@Composable
fun Cat_camTheme(
    darkTheme: Boolean = false,
    dynamicColor: Boolean = false,
    content: @Composable () -> Unit,
) {
    MaterialTheme(
        colorScheme = TossLightScheme,
        typography = Typography,
        content = content,
    )
}
