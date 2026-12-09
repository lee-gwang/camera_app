package com.example.cat_cam.pairing

import android.content.Context
import android.net.Uri
import androidx.core.content.edit
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.UUID

/**
 * 카메라 폰의 QR에 담기는 연동 정보 (docs/PROTOCOL.md "1. 연동 QR").
 * - [id]: 카메라 고유 ID (앱 설치마다 하나)
 * - [key]: 비밀키. 이걸 아는 뷰어만 영상을 볼 수 있다. 같은 QR을 가족 여러 명(최대 3명)이 찍어도 된다
 * - [host]: 같은 와이파이용 카메라 IP (외부망 모드면 빈 값)
 * - [name]: 카메라 폰에서 정한 카메라 이름
 */
data class PairInfo(val id: String, val key: String, val host: String, val name: String) {
    fun toUri(): String = Uri.Builder()
        .scheme(SCHEME).authority(HOST)
        .appendQueryParameter("id", id)
        .appendQueryParameter("key", key)
        .appendQueryParameter("ip", host)
        .appendQueryParameter("name", name)
        .build()
        .toString()

    companion object {
        const val SCHEME = "catcam"
        const val HOST = "pair"

        fun parse(text: String?): PairInfo? {
            val uri = runCatching { Uri.parse(text ?: return null) }.getOrNull() ?: return null
            if (uri.scheme != SCHEME || uri.host != HOST) return null
            val id = uri.getQueryParameter("id")?.takeIf { it.isNotBlank() } ?: return null
            val key = uri.getQueryParameter("key")?.takeIf { it.isNotBlank() } ?: return null
            return PairInfo(
                id = id,
                key = key,
                host = uri.getQueryParameter("ip").orEmpty(),
                name = uri.getQueryParameter("name")?.takeIf { it.isNotBlank() } ?: "냥캠 카메라",
            )
        }
    }
}

/** 뷰어가 연동해 둔 카메라 1대. [alias]는 이 뷰어만 쓰는 별명 (없으면 카메라 이름). */
data class SavedCamera(val info: PairInfo, val alias: String? = null) {
    val id: String get() = info.id
    val displayName: String get() = alias?.takeIf { it.isNotBlank() } ?: info.name
}

/** 카메라를 보는 사람 1명 (카메라 폰 쪽 목록). */
/** 카메라에 등록된 보는 사람. [device]는 기기 이름 (예전 버전 앱이면 빈 값). */
data class ViewerMember(val id: String, val name: String, val device: String = "")

/** 카메라가 뷰어 연결 요청을 받았을 때의 판정. */
enum class Admission { OK, FULL, REMOVED }

object PairingStore {
    /** 뷰어 1명이 연동할 수 있는 카메라 수. */
    const val MAX_CAMERAS = 3

    /** 카메라 1대를 볼 수 있는 사람 수. */
    const val MAX_VIEWERS = 3

    const val DEFAULT_CAMERA_NAME = "냥캠 카메라"
    const val DEFAULT_VIEWER_NAME = "보는 사람"
    const val NAME_MAX = 20

    private const val PREFS = "pairing"

    // 카메라 역할일 때 이 기기의 신원
    private const val KEY_CAMERA_ID = "camera_id"
    private const val KEY_CAMERA_SECRET = "camera_secret"
    private const val KEY_CAMERA_NAME = "camera_name"
    private const val KEY_MEMBERS = "camera_members"
    private const val KEY_BLOCKED = "camera_blocked"

    // 뷰어 역할일 때
    private const val KEY_PAIRED = "paired_uri" // 예전(카메라 1대) 저장값 → cameras로 옮긴다
    private const val KEY_CAMERAS = "cameras"
    private const val KEY_SELECTED = "selected_camera"
    private const val KEY_VIEWER_ID = "viewer_id"
    private const val KEY_VIEWER_NAME = "viewer_name"

    private val _cameras = MutableStateFlow<List<SavedCamera>>(emptyList())
    val cameras: StateFlow<List<SavedCamera>> = _cameras.asStateFlow()

    private val _selectedId = MutableStateFlow<String?>(null)
    val selectedId: StateFlow<String?> = _selectedId.asStateFlow()

    private val _myName = MutableStateFlow(DEFAULT_VIEWER_NAME)
    val myName: StateFlow<String> = _myName.asStateFlow()

    private val _cameraName = MutableStateFlow(DEFAULT_CAMERA_NAME)
    val cameraName: StateFlow<String> = _cameraName.asStateFlow()

    private val _members = MutableStateFlow<List<ViewerMember>>(emptyList())
    val members: StateFlow<List<ViewerMember>> = _members.asStateFlow()

    fun load(context: Context) {
        val p = prefs(context)
        var list = parseCameras(p.getString(KEY_CAMERAS, null))
        PairInfo.parse(p.getString(KEY_PAIRED, null))?.let { old ->
            if (list.none { it.id == old.id }) list = listOf(SavedCamera(old)) + list
            p.edit { remove(KEY_PAIRED); putString(KEY_CAMERAS, camerasJson(list)) }
        }
        _cameras.value = list
        _selectedId.value = p.getString(KEY_SELECTED, null)?.takeIf { id -> list.any { it.id == id } }
            ?: list.firstOrNull()?.id
        _myName.value = p.getString(KEY_VIEWER_NAME, null) ?: DEFAULT_VIEWER_NAME
        _cameraName.value = p.getString(KEY_CAMERA_NAME, null) ?: DEFAULT_CAMERA_NAME
        _members.value = parseMembers(p.getString(KEY_MEMBERS, null))
    }

    // ---- 카메라 쪽 ----

    /** 이 카메라의 연동 정보. 처음 호출 시 ID·비밀키를 만든다. [host]는 지금 와이파이 IP. */
    fun cameraInfo(context: Context, host: String): PairInfo {
        val p = prefs(context)
        val id = p.getString(KEY_CAMERA_ID, null) ?: UUID.randomUUID().toString().also {
            p.edit { putString(KEY_CAMERA_ID, it) }
        }
        val secret = p.getString(KEY_CAMERA_SECRET, null) ?: newSecret().also {
            p.edit { putString(KEY_CAMERA_SECRET, it) }
        }
        return PairInfo(id, secret, host, p.getString(KEY_CAMERA_NAME, null) ?: DEFAULT_CAMERA_NAME)
    }

    fun setCameraName(context: Context, name: String) {
        val v = clean(name).ifEmpty { DEFAULT_CAMERA_NAME }
        prefs(context).edit { putString(KEY_CAMERA_NAME, v) }
        _cameraName.value = v
    }

    /** 비밀키를 새로 만든다 → 기존에 연동된 뷰어는 전부 다시 QR을 찍어야 한다. 보는 사람 목록도 비운다. */
    fun resetCameraKey(context: Context) {
        prefs(context).edit {
            putString(KEY_CAMERA_SECRET, newSecret())
            remove(KEY_MEMBERS)
            remove(KEY_BLOCKED)
        }
        _members.value = emptyList()
    }

    /** 뷰어가 보낸 키가 맞는지 (시간차 공격 방지용 상수 시간 비교). */
    fun isValidKey(context: Context, key: String?): Boolean {
        val secret = prefs(context).getString(KEY_CAMERA_SECRET, null) ?: return false
        if (key == null) return false
        return MessageDigest.isEqual(secret.toByteArray(), key.toByteArray())
    }

    /**
     * 뷰어 [viewerId]가 보려고 할 때: 이미 등록된 사람이면 별명만 갱신하고 OK,
     * 새 사람이면 [MAX_VIEWERS]명이 안 찼을 때만 등록. 내보낸 사람은 "새 QR" 전까지 거절.
     */
    @Synchronized
    fun admit(context: Context, viewerId: String, name: String, device: String = ""): Admission {
        val p = prefs(context)
        if (viewerId in blocked(context)) return Admission.REMOVED
        val list = _members.value
        val cleanName = clean(name).ifEmpty { DEFAULT_VIEWER_NAME }
        val updated = when {
            list.any { it.id == viewerId } -> list.map {
                if (it.id == viewerId) it.copy(name = cleanName, device = device.ifBlank { it.device }) else it
            }
            list.size >= MAX_VIEWERS -> return Admission.FULL
            else -> list + ViewerMember(viewerId, cleanName, device.take(40))
        }
        if (updated != list) {
            p.edit { putString(KEY_MEMBERS, membersJson(updated)) }
            _members.value = updated
        }
        return Admission.OK
    }

    /** 보는 사람 내보내기 ("새 QR"을 누르기 전까진 다시 못 들어온다). */
    @Synchronized
    fun removeMember(context: Context, viewerId: String) {
        val updated = _members.value.filterNot { it.id == viewerId }
        val blocked = blocked(context) + viewerId
        prefs(context).edit {
            putString(KEY_MEMBERS, membersJson(updated))
            putString(KEY_BLOCKED, JSONArray(blocked.toList()).toString())
        }
        _members.value = updated
    }

    private fun blocked(context: Context): Set<String> {
        val arr = runCatching { JSONArray(prefs(context).getString(KEY_BLOCKED, "[]")) }.getOrNull() ?: return emptySet()
        return (0 until arr.length()).map { arr.getString(it) }.toSet()
    }

    // ---- 뷰어 쪽 ----

    /** 이 뷰어 기기의 고유 ID (카메라가 보는 사람을 구분하는 데 쓴다). */
    fun viewerId(context: Context): String {
        val p = prefs(context)
        return p.getString(KEY_VIEWER_ID, null) ?: UUID.randomUUID().toString().also {
            p.edit { putString(KEY_VIEWER_ID, it) }
        }
    }

    fun setMyName(context: Context, name: String) {
        val v = clean(name).ifEmpty { DEFAULT_VIEWER_NAME }
        prefs(context).edit { putString(KEY_VIEWER_NAME, v) }
        _myName.value = v
    }

    enum class AddResult { ADDED, UPDATED, FULL }

    /** QR로 카메라 추가. 이미 있는 카메라면 키·이름만 갱신 (별명 유지). 최대 [MAX_CAMERAS]대. */
    fun addCamera(context: Context, info: PairInfo): AddResult {
        val list = _cameras.value
        val result: AddResult
        val updated = if (list.any { it.id == info.id }) {
            result = AddResult.UPDATED
            list.map { if (it.id == info.id) it.copy(info = info) else it }
        } else {
            if (list.size >= MAX_CAMERAS) return AddResult.FULL
            result = AddResult.ADDED
            list + SavedCamera(info)
        }
        saveCameras(context, updated)
        select(context, info.id)
        return result
    }

    fun removeCamera(context: Context, id: String) {
        val updated = _cameras.value.filterNot { it.id == id }
        saveCameras(context, updated)
        if (_selectedId.value == id) select(context, updated.firstOrNull()?.id)
    }

    fun renameCamera(context: Context, id: String, alias: String) {
        saveCameras(context, _cameras.value.map { if (it.id == id) it.copy(alias = clean(alias).ifEmpty { null }) else it })
    }

    /** 카메라가 연결 때 알려준 최신 카메라 이름으로 갱신 (가족 초대 QR에도 이 이름이 들어간다). */
    fun updateCameraName(context: Context, id: String, name: String) {
        val v = clean(name)
        if (v.isEmpty()) return
        val list = _cameras.value
        if (list.none { it.id == id && it.info.name != v }) return
        saveCameras(context, list.map { if (it.id == id) it.copy(info = it.info.copy(name = v)) else it })
    }

    fun select(context: Context, id: String?) {
        prefs(context).edit { if (id == null) remove(KEY_SELECTED) else putString(KEY_SELECTED, id) }
        _selectedId.value = id
    }

    private fun saveCameras(context: Context, list: List<SavedCamera>) {
        prefs(context).edit { putString(KEY_CAMERAS, camerasJson(list)) }
        _cameras.value = list
    }

    // ---- 저장 형식 (JSON) ----

    private fun camerasJson(list: List<SavedCamera>) = JSONArray(
        list.map { JSONObject().put("uri", it.info.toUri()).put("alias", it.alias ?: "") },
    ).toString()

    private fun parseCameras(json: String?): List<SavedCamera> {
        val arr = runCatching { JSONArray(json ?: return emptyList()) }.getOrNull() ?: return emptyList()
        return (0 until arr.length()).mapNotNull { i ->
            val o = arr.optJSONObject(i) ?: return@mapNotNull null
            PairInfo.parse(o.optString("uri"))?.let { SavedCamera(it, o.optString("alias").ifEmpty { null }) }
        }
    }

    private fun membersJson(list: List<ViewerMember>) = JSONArray(
        list.map { JSONObject().put("id", it.id).put("name", it.name).put("device", it.device) },
    ).toString()

    private fun parseMembers(json: String?): List<ViewerMember> {
        val arr = runCatching { JSONArray(json ?: return emptyList()) }.getOrNull() ?: return emptyList()
        return (0 until arr.length()).mapNotNull { i ->
            val o = arr.optJSONObject(i) ?: return@mapNotNull null
            ViewerMember(o.optString("id").ifEmpty { return@mapNotNull null }, o.optString("name"), o.optString("device"))
        }
    }

    /** 별명·이름 다듬기: 앞뒤 공백 제거, 줄바꿈 제거, [NAME_MAX]자까지. */
    fun clean(name: String): String = name.replace(Regex("\\s+"), " ").trim().take(NAME_MAX)

    private fun newSecret(): String {
        val bytes = ByteArray(24).also { SecureRandom().nextBytes(it) }
        return bytes.joinToString("") { "%02x".format(it) }
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
