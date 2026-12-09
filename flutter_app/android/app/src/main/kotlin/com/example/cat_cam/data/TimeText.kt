package com.example.cat_cam.data

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** "방금 전", "5분 전", "오후 3:12" 같은 짧은 시간 표기. */
fun relativeTimeText(millis: Long, now: Long = System.currentTimeMillis()): String {
    if (millis <= 0L) return "기록 없음"
    val diffMin = (now - millis) / 60_000
    return when {
        diffMin < 1 -> "방금 전"
        diffMin < 60 -> "${diffMin}분 전"
        diffMin < 24 * 60 -> "${diffMin / 60}시간 전"
        else -> SimpleDateFormat("M/d a h:mm", Locale.KOREA).format(Date(millis))
    }
}

fun clockText(millis: Long): String =
    if (millis <= 0L) "--:--" else SimpleDateFormat("a h:mm", Locale.KOREA).format(Date(millis))

/** 감지 시작부터 지난 분: "3분째", "1시간 5분째". */
fun durationText(sinceMillis: Long, now: Long = System.currentTimeMillis()): String {
    if (sinceMillis <= 0L) return ""
    val m = ((now - sinceMillis) / 60_000).coerceAtLeast(0)
    return when {
        m < 1 -> "방금 시작"
        m < 60 -> "${m}분째"
        else -> "${m / 60}시간 ${m % 60}분째"
    }
}
