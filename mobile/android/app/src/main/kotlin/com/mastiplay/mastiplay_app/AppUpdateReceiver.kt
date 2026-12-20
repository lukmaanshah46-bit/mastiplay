package com.mastiplay.mastiplay_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Automatically relaunches MastiPlay after an in-place app update completes,
 * preserving all local session data, messages, followers, and coins.
 */
class AppUpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (launch != null) {
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                context.startActivity(launch)
            }
        }
    }
}
