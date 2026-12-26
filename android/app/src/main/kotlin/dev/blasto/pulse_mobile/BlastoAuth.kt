package dev.blasto.pulse_mobile

import android.app.Activity
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent

object BlastoAuth {
    const val channelName = "dev.blasto.pulse_mobile/auth"

    fun open(activity: Activity, url: String): Boolean {
        return try {
            CustomTabsIntent.Builder()
                .setShareState(CustomTabsIntent.SHARE_STATE_OFF)
                .build()
                .launchUrl(activity, Uri.parse(url))
            true
        } catch (_: Exception) {
            false
        }
    }
}
