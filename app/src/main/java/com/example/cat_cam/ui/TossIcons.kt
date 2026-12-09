package com.example.cat_cam.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.graphics.PathParser
import androidx.compose.ui.graphics.asComposePath
import com.example.cat_cam.ui.theme.TossBlue
import com.example.cat_cam.ui.theme.TossBlueSoft
import com.example.cat_cam.ui.theme.TossGreen
import com.example.cat_cam.ui.theme.TossInk900

enum class TossIconKind { CatMascot, CameraDevice, ViewerPhone, LiveStream, FloatingPip, PersonAvatar, SleepMoon }

@Composable
fun TossIcon(kind: TossIconKind, size: Dp = 28.dp, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        val k = this.size.minDimension / 48f
        scale(k, k, pivot = Offset.Zero) {
            when (kind) {
                TossIconKind.CatMascot -> {
                    val fur = Brush.linearGradient(
                        listOf(Color(0xFFFFC46B), Color(0xFFEC8B26)),
                        start = Offset(10f, 8f),
                        end = Offset(38f, 41f),
                    )
                    drawPath(
                        svg("M9 19L10.6 9.6C10.9 7.8 13.1 7.1 14.4 8.3L20.5 14.2H27.5L33.6 8.3C34.9 7.1 37.1 7.8 37.4 9.6L39 19C40.3 21.8 41 24.8 41 27.6C41 35.4 33.6 40.5 24 40.5C14.4 40.5 7 35.4 7 27.6C7 24.8 7.7 21.8 9 19Z"),
                        brush = fur,
                    )
                    drawPath(svg("M12.2 17.8L13.3 11.4L18.4 16.3Z"), Color(0xFFFFE7C4))
                    drawPath(svg("M35.8 17.8L34.7 11.4L29.6 16.3Z"), Color(0xFFFFE7C4))
                    drawRoundRect(Color(0xFFDC7918), Offset(22.5f, 14.2f), Size(3f, 6.4f), CornerRadius(1.5f))
                    drawCircle(Color(0xFF1F2733), 2.9f, Offset(17.2f, 25.5f))
                    drawCircle(Color(0xFF1F2733), 2.9f, Offset(30.8f, 25.5f))
                    drawCircle(Color.White, 0.95f, Offset(16.3f, 24.5f))
                    drawCircle(Color.White, 0.95f, Offset(29.9f, 24.5f))
                    drawCircle(Color(0xFFFFF4E2), 4.1f, Offset(20.9f, 31.2f))
                    drawCircle(Color(0xFFFFF4E2), 4.1f, Offset(27.1f, 31.2f))
                    drawOval(Color(0xFF263040), Offset(21.6f, 26.8f), Size(4.8f, 3.5f))
                }
                TossIconKind.CameraDevice -> {
                    drawOval(Color(0xFFC5CFDD), Offset(13f, 37f), Size(22f, 6f))
                    drawRoundRect(Color(0xFFB7C3D3), Offset(21.2f, 31.8f), Size(5.6f, 7f), CornerRadius(2.2f))
                    drawRoundRect(Color(0xFFE6ECF4), Offset(11.5f, 5.5f), Size(25f, 28.5f), CornerRadius(12.5f))
                    drawRoundRect(Color(0xFF1F2937), Offset(15.3f, 9.3f), Size(17.4f, 20.8f), CornerRadius(8.7f))
                    drawCircle(TossBlue, 5.6f, Offset(24f, 19.2f))
                    drawCircle(Color(0xFF122444), 2.8f, Offset(24f, 19.2f))
                    drawCircle(Color(0xFFC2E0FF), 1.15f, Offset(22.2f, 17.4f))
                    drawCircle(TossGreen, 1.15f, Offset(24f, 26.8f))
                }
                TossIconKind.ViewerPhone -> {
                    drawRoundRect(Color(0xFF283241), Offset(11f, 5f), Size(26f, 38f), CornerRadius(6.5f))
                    drawRoundRect(TossBlueSoft, Offset(14f, 9f), Size(20f, 29.5f), CornerRadius(3.8f))
                    drawCircle(TossBlue, 6.4f, Offset(24f, 23.5f))
                    drawPath(svg("M22.4 20.8L27.1 23.5L22.4 26.2Z"), Color.White)
                }
                TossIconKind.LiveStream -> {
                    drawRoundRect(TossBlue, Offset(5f, 11f), Size(27f, 26f), CornerRadius(7.5f))
                    drawPath(svg("M32 19.5L40.4 14.3C41.6 13.6 43 14.4 43 15.8V32.2C43 33.6 41.6 34.4 40.4 33.7L32 28.5Z"), Color(0xFF8CC0FF))
                    drawCircle(Color.White, 2.8f, Offset(13f, 19f))
                }
                TossIconKind.FloatingPip -> {
                    drawRoundRect(Color(0xFFE3E8EF), Offset(5f, 8f), Size(38f, 32f), CornerRadius(8f))
                    drawRoundRect(TossBlue, Offset(20.5f, 20f), Size(18.5f, 15.5f), CornerRadius(5f))
                    drawCircle(Color(0xFFFFB44C), 3.8f, Offset(29.8f, 27.8f))
                }
                TossIconKind.PersonAvatar -> {
                    drawCircle(TossBlueSoft, 19f, Offset(24f, 24f))
                    drawCircle(TossBlue, 5.8f, Offset(24f, 18.5f))
                    drawPath(
                        svg("M13.8 35.2C15.7 30.5 19.5 27.8 24 27.8C28.5 27.8 32.3 30.5 34.2 35.2"),
                        color = TossBlue,
                        style = Stroke(width = 4.2f, cap = StrokeCap.Round),
                    )
                }
                TossIconKind.SleepMoon -> {
                    drawPath(
                        svg("M29.5 9.5C23 10.6 18 16.3 18 23.2C18 30.8 24.2 37 31.8 37C34.1 37 36.2 36.4 38.1 35.4C35.7 37.5 32.4 38.8 28.8 38.8C20.5 38.8 13.8 32.1 13.8 23.8C13.8 16 19.7 9.6 27.4 8.8C28.1 8.7 28.9 9 29.5 9.5Z"),
                        Color(0xFFFFB82E),
                    )
                    drawPath(
                        svg("M11.5 35.5H28.5C31.7 35.5 34.2 33 34.2 29.9C34.2 27 32.1 24.7 29.3 24.4C28.4 20.7 25.1 18 21.1 18C16.5 18 12.8 21.6 12.6 26.2C9.9 26.7 7.8 29.1 7.8 31.8C7.8 33.9 9.5 35.5 11.5 35.5Z"),
                        Color(0xFFD5DCE6),
                    )
                }
            }
        }
    }
}

private fun svg(d: String): Path = PathParser.createPathFromPathData(d).asComposePath()
