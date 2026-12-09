package com.example.cat_cam.ui

import android.graphics.Paint
import android.os.SystemClock
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import kotlinx.coroutines.delay

/**
 * [CatSceneRenderer]의 네 가지 상태별 애니메이션(놀기·잠자기·산책·병원)을 Compose 화면에서 실시간으로 재생한다.
 */
@Composable
fun AnimatedCatScene(
    modifier: Modifier = Modifier,
    confidence: Int = 98,
    cameraLabel: String = "거실",
    mode: CatSceneRenderer.Mode = CatSceneRenderer.Mode.PLAY,
) {
    val startAt = remember { SystemClock.elapsedRealtime() }
    val elapsed = remember { mutableLongStateOf(0L) }
    val paint = remember { Paint(Paint.ANTI_ALIAS_FLAG) }

    LaunchedEffect(Unit) {
        while (true) {
            elapsed.longValue = SystemClock.elapsedRealtime() - startAt
            delay(16L)
        }
    }

    Canvas(modifier) {
        val t = elapsed.longValue
        drawIntoCanvas { drawScopeCanvas ->
            val c = drawScopeCanvas.nativeCanvas
            val w = CatSceneRenderer.WIDTH
            val h = CatSceneRenderer.HEIGHT
            val scale = minOf(size.width / w, size.height / h)
            c.save()
            c.translate((size.width - w * scale) / 2f, (size.height - h * scale) / 2f)
            c.scale(scale, scale)
            CatSceneRenderer.drawScene(c, paint, t, confidence, cameraLabel, mode)
            c.restore()
        }
    }
}
