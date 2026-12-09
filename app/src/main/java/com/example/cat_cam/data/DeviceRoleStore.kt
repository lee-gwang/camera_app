package com.example.cat_cam.data

import android.content.Context
import androidx.core.content.edit
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * 이 기기가 맡은 역할.
 * - [CAMERA]: 집에 두는 공기계. 카메라로 촬영해서 보낸다.
 * - [VIEWER]: 내 폰. 카메라 영상을 받아서 본다.
 */
enum class DeviceRole { UNSET, CAMERA, VIEWER }

object DeviceRoleStore {
    private const val PREFS = "device_role"
    private const val KEY_ROLE = "role"

    private val _role = MutableStateFlow(DeviceRole.UNSET)
    val role: StateFlow<DeviceRole> = _role.asStateFlow()

    fun load(context: Context): DeviceRole {
        val name = prefs(context).getString(KEY_ROLE, null)
        val role = DeviceRole.entries.firstOrNull { it.name == name } ?: DeviceRole.UNSET
        _role.value = role
        return role
    }

    fun set(context: Context, role: DeviceRole) {
        prefs(context).edit { putString(KEY_ROLE, role.name) }
        _role.value = role
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
