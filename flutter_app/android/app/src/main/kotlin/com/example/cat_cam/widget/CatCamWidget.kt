package com.example.cat_cam.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.example.cat_cam.MainActivity
import com.example.cat_cam.R
import com.example.cat_cam.data.CatStatus
import com.example.cat_cam.data.CatStatusStore
import com.example.cat_cam.data.durationText
import com.example.cat_cam.data.relativeTimeText

// 깔끔한 토스 화이트·다크슬레이트 위젯 팔레트
private val Glass = ColorProvider(Color(0xF2191F28))
private val Room = ColorProvider(Color(0xFF222A36))
private val Ink = ColorProvider(Color(0xFFFFFFFF))
private val InkSoft = ColorProvider(Color(0xB3FFFFFF))
private val Fur = ColorProvider(Color(0xFFFFA940))
private val FloorInk = ColorProvider(Color(0xFF151B24))
private val Toy2 = ColorProvider(Color(0xFF3182F6))
private val LiveBg = ColorProvider(Color(0x2EF04452))
private val LiveText = ColorProvider(Color(0xFFFFB3BB))
private val LiveDot = ColorProvider(Color(0xFFF04452))
private val IdleBg = ColorProvider(Color(0x24FFFFFF))

/** 홈 화면·잠금화면 위젯: 반려동물 지금 상태(산책 중 등, 가족 공유) + 고양이 감지 여부 + 최근 CCTV 스냅샷. */
class CatCamWidget : GlanceAppWidget() {

    companion object {
        private val SMALL = DpSize(110.dp, 110.dp)
        private val WIDE = DpSize(250.dp, 110.dp)
        private val LARGE = DpSize(250.dp, 200.dp)
    }

    override val sizeMode = SizeMode.Responsive(setOf(SMALL, WIDE, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val status = CatStatusStore.load(context)
        val snapshot = CatStatusStore.loadSnapshot(context)
        provideContent {
            WidgetBody(status, snapshot?.let { ImageProvider(it) })
        }
    }

    @Composable
    private fun WidgetBody(status: CatStatus, snapshot: ImageProvider?) {
        val size = LocalSize.current
        Box(
            modifier = GlanceModifier
                .fillMaxSize()
                .cornerRadius(24.dp)
                .background(Glass)
                .clickable(actionStartActivity<MainActivity>()),
        ) {
            if (!status.isViewerMode) {
                Column(
                    GlanceModifier.fillMaxSize().padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    AppIcon(34.dp)
                    Spacer(GlanceModifier.height(6.dp))
                    Text(
                        "카메라 모드 동작 중",
                        style = TextStyle(color = Ink, fontSize = 14.sp, fontWeight = FontWeight.Bold),
                        maxLines = 1,
                    )
                    Spacer(GlanceModifier.height(2.dp))
                    Text(
                        "보는 폰에서 치즈 상태를 확인할 수 있어요",
                        style = TextStyle(color = InkSoft, fontSize = 11.sp),
                        maxLines = 2,
                    )
                }
            } else when {
                size.height >= LARGE.height -> Column(GlanceModifier.fillMaxSize()) {
                    Header(status, GlanceModifier.padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 8.dp))
                    CamView(snapshot, GlanceModifier.fillMaxWidth().defaultWeight().padding(horizontal = 10.dp))
                    Footer(status, GlanceModifier.padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 12.dp))
                }
                size.width >= WIDE.width -> Row(
                    GlanceModifier.fillMaxSize().padding(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    CamView(snapshot, GlanceModifier.width(120.dp).fillMaxHeight())
                    Spacer(GlanceModifier.width(10.dp))
                    Column(GlanceModifier.defaultWeight()) {
                        Header(status)
                        Spacer(GlanceModifier.height(6.dp))
                        Message(status)
                    }
                }
                else -> Column(
                    GlanceModifier.fillMaxSize().padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    AppIcon(34.dp)
                    Spacer(GlanceModifier.height(6.dp))
                    LivePill(status.detected)
                    Spacer(GlanceModifier.height(4.dp))
                    Text(
                        when {
                            status.petText.isNotBlank() -> status.petText
                            status.detected -> "치즈 있어요"
                            else -> relativeTimeText(status.lastSeenMillis)
                        },
                        style = TextStyle(color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Bold),
                        maxLines = 1,
                    )
                    if (status.petText.isNotBlank()) {
                        Text(
                            "${clockText(status.petSinceMillis)}부터",
                            style = TextStyle(color = InkSoft, fontSize = 11.sp),
                            maxLines = 1,
                        )
                    }
                }
            }
        }
    }

    @Composable
    private fun AppIcon(side: androidx.compose.ui.unit.Dp) {
        Box(
            GlanceModifier.size(side).cornerRadius(side * 0.3f).background(Fur),
            contentAlignment = Alignment.Center,
        ) {
            Image(
                provider = ImageProvider(R.drawable.ic_stat_cat),
                contentDescription = null,
                colorFilter = ColorFilter.tint(FloorInk),
                modifier = GlanceModifier.size(side * 0.7f),
            )
        }
    }

    @Composable
    private fun Header(status: CatStatus, modifier: GlanceModifier = GlanceModifier) {
        Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            AppIcon(20.dp)
            Spacer(GlanceModifier.width(7.dp))
            Text(
                "냥캠 · ${status.cameraName}",
                style = TextStyle(color = Ink, fontSize = 14.sp, fontWeight = FontWeight.Medium),
                modifier = GlanceModifier.defaultWeight(),
                maxLines = 1,
            )
            LivePill(status.detected)
        }
    }

    @Composable
    private fun LivePill(live: Boolean) {
        Row(
            GlanceModifier.cornerRadius(99.dp).background(if (live) LiveBg else IdleBg)
                .padding(horizontal = 8.dp, vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(GlanceModifier.size(7.dp).cornerRadius(4.dp).background(if (live) LiveDot else InkSoft)) {}
            Spacer(GlanceModifier.width(5.dp))
            Text(
                if (live) "LIVE" else "대기",
                style = TextStyle(
                    color = if (live) LiveText else InkSoft,
                    fontSize = 11.sp, fontWeight = FontWeight.Bold,
                ),
            )
        }
    }

    @Composable
    private fun CamView(snapshot: ImageProvider?, modifier: GlanceModifier) {
        Box(modifier.cornerRadius(14.dp).background(Room), contentAlignment = Alignment.Center) {
            if (snapshot != null) {
                Image(
                    provider = snapshot,
                    contentDescription = "거실 CCTV 최근 스냅샷",
                    contentScale = ContentScale.Crop,
                    modifier = GlanceModifier.fillMaxSize(),
                )
            } else {
                Text("CAM 01 연결 대기", style = TextStyle(color = InkSoft, fontSize = 12.sp))
            }
        }
    }

    @Composable
    private fun Message(status: CatStatus) {
        Column {
            if (status.petText.isNotBlank()) {
                Text(
                    "지금 ${status.petText}",
                    style = TextStyle(color = Fur, fontSize = 16.sp, fontWeight = FontWeight.Bold),
                    maxLines = 1,
                )
                Text(
                    "${clockText(status.petSinceMillis)}부터 · ${status.petBy}",
                    style = TextStyle(color = InkSoft, fontSize = 12.sp),
                    maxLines = 1,
                )
                Spacer(GlanceModifier.height(4.dp))
            }
            Text(
                if (status.detected) "치즈가 ${status.activity.ifBlank { "거실에 있어요" }}" else "치즈 자리 비움",
                style = TextStyle(color = Ink, fontSize = 16.sp, fontWeight = FontWeight.Bold),
                maxLines = 2,
            )
            Spacer(GlanceModifier.height(2.dp))
            Text(
                if (status.detected) {
                    "${durationText(status.detectedSinceMillis)} · 고양이 ${status.confidence}%"
                } else {
                    "마지막 목격 ${relativeTimeText(status.lastSeenMillis)}"
                },
                style = TextStyle(color = InkSoft, fontSize = 12.sp),
                maxLines = 1,
            )
        }
    }

    @Composable
    private fun Footer(status: CatStatus, modifier: GlanceModifier) {
        Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(GlanceModifier.defaultWeight()) { Message(status) }
            Spacer(GlanceModifier.width(10.dp))
            if (status.detected) Meter()
            else Text(
                "⟳",
                style = TextStyle(color = InkSoft, fontSize = 18.sp),
                modifier = GlanceModifier.clickable(actionRunCallback<RefreshAction>()),
            )
        }
    }

    /** 목업의 노란 이퀄라이저 막대 (위젯은 애니메이션이 없어 정지된 모양). */
    @Composable
    private fun Meter() {
        Row(GlanceModifier.height(26.dp), verticalAlignment = Alignment.Bottom) {
            listOf(10, 22, 14, 24, 8).forEachIndexed { i, h ->
                if (i > 0) Spacer(GlanceModifier.width(3.dp))
                Box(GlanceModifier.width(4.dp).height(h.dp).cornerRadius(2.dp).background(Toy2)) {}
            }
        }
    }
}

private fun clockText(millis: Long): String {
    val c = java.util.Calendar.getInstance().apply { timeInMillis = millis }
    return "%02d:%02d".format(c.get(java.util.Calendar.HOUR_OF_DAY), c.get(java.util.Calendar.MINUTE))
}

/** 위젯의 ⟳ 버튼: 저장된 최신 상태로 다시 그린다. */
class RefreshAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        CatCamWidget().update(context, glanceId)
    }
}

class CatCamWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = CatCamWidget()
}
