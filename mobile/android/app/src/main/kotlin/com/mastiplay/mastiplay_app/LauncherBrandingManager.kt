package com.mastiplay.mastiplay_app

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * Switches between pre-bundled Android launcher activity-aliases for dynamic icon/name branding.
 */
class LauncherBrandingManager(private val context: Context) {
    private val aliases = listOf(
        "com.mastiplay.mastiplay_app.LauncherDefault",
        "com.mastiplay.mastiplay_app.LauncherNeon",
        "com.mastiplay.mastiplay_app.LauncherGold"
    )

    fun switchLauncherAlias(selectedAliasSuffixOrFull: String): Map<String, Any> {
        val normalizedTarget = when {
            selectedAliasSuffixOrFull.contains("Neon", ignoreCase = true) -> aliases[1]
            selectedAliasSuffixOrFull.contains("Gold", ignoreCase = true) -> aliases[2]
            else -> aliases[0]
        }

        val pm = context.packageManager
        for (alias in aliases) {
            val state = if (alias == normalizedTarget) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            pm.setComponentEnabledSetting(
                ComponentName(context, alias),
                state,
                PackageManager.DONT_KILL_APP
            )
        }
        return mapOf("ok" to true, "activeAlias" to normalizedTarget)
    }
}
