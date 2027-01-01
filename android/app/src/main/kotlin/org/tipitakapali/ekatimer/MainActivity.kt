// android/app/src/main/kotlin/org/tipitakapali/ekatimer/MainActivity.kt

package org.tipitakapali.ekatimer

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import androidx.activity.enableEdgeToEdge
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    private val WIDGET_CHANNEL = "org.tipitakapali.ekatimer/widget"
    private val BATTERY_CHANNEL = "org.tipitakapali.ekatimer/background_settings"
    private var widgetTimerMode: String? = null
    private var widgetTimerDuration: Int? = null
    private var widgetAction: String? = null
    private var widgetStatsPeriod: String? = null
    private var methodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        if (intent?.getIntExtra("from_alarm", -1) != -1) {
            window.addFlags(
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        readWidgetIntent(intent)

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WIDGET_CHANNEL
        )
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateAllWidgets" -> {
                    val transparent = call.argument<Boolean>("transparent") ?: false
                    MeditationTimerWidget.updateAllWidgets(
                        applicationContext,
                        transparent
                    )
                    result.success(null)
                }
                "getWidgetAction" -> {
                    val data = mutableMapOf<String, Any>()
                    if (widgetTimerMode != null) {
                        data["timerMode"] = widgetTimerMode!!
                        data["timerDuration"] = widgetTimerDuration ?: 0
                    }
                    if (widgetAction != null) {
                        data["action"] = widgetAction!!
                        data["statsPeriod"] = widgetStatsPeriod ?: "week"
                    }
                    if (intent?.getIntExtra("from_alarm", -1) != -1) {
                        data["fromAlarm"] = true
                    }

                    widgetTimerMode = null
                    widgetTimerDuration = null
                    widgetAction = null
                    widgetStatsPeriod = null

                    intent?.removeExtra("widget_timer_mode")
                    intent?.removeExtra("widget_timer_duration")
                    intent?.removeExtra("widget_action")
                    intent?.removeExtra("widget_stats_period")
                    intent?.removeExtra("from_alarm")

                    result.success(data.ifEmpty { null })
                }
                else -> result.notImplemented()
            }
        }

        // ── Battery / Background Settings channel ─────────────────────
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BATTERY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isBatteryOptimizationIgnored" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                "requestIgnoreBatteryOptimization" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName")
                        )
                        startActivity(intent)
                        result.success(null)
                    } catch (e: Exception) {
                        // Fallback: open app details page
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e2: Exception) {
                            result.error("ACTIVITY_NOT_FOUND", e2.message, null)
                        }
                    }
                }
                "openOemBackgroundSettings" -> {
                    try {
                        startActivity(buildOemIntent())
                        result.success(null)
                    } catch (e: Exception) {
                        // Fallback: open app details page
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e2: Exception) {
                            result.error("ACTIVITY_NOT_FOUND", e2.message, null)
                        }
                    }
                }
                "getDndStatus" -> {
                    result.success(getDndStatusMap())
                }
                "openDndSettings" -> {
                    openDndSettings()
                    result.success(null)
                }
                "requestDndPolicyAccess" -> {
                    requestDndPolicyAccess()
                    result.success(null)
                }
                "prepareDndForSession" -> {
                    result.success(prepareDndForSession())
                }
                "restoreDndAfterSession" -> {
                    restoreDndAfterSession()
                    result.success(true)
                }
                "openSoundSettings" -> {
                    openSoundSettings()
                    result.success(null)
                }
                "openAppNotificationSettings" -> {
                    openAppNotificationSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun buildOemIntent(): Intent {
        val manufacturer = Build.MANUFACTURER.lowercase()
        return when {
            manufacturer.contains("xiaomi") -> {
                Intent().apply {
                    component = ComponentName(
                        "com.miui.securitycenter",
                        "com.miui.securitycenter.backgroundpermission.PermissionsEditorActivity"
                    )
                    putExtra("package_name", packageName)
                }
            }
            manufacturer.contains("huawei") || manufacturer.contains("honor") -> {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            }
            manufacturer.contains("oppo") || manufacturer.contains("realme") -> {
                Intent().apply {
                    component = ComponentName(
                        "com.coloros.safecenter",
                        "com.coloros.safecenter.startupapp.StartupAppListActivity"
                    )
                }
            }
            manufacturer.contains("vivo") -> {
                Intent().apply {
                    component = ComponentName(
                        "com.vivo.permissionmanager",
                        "com.vivo.permissionmanager.activity.SoftPermissionDetailActivity"
                    )
                    putExtra("packagename", packageName)
                }
            }
            manufacturer.contains("oneplus") -> {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            }
            manufacturer.contains("samsung") -> {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            }
            else -> {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        readWidgetIntent(intent)
        if (intent.getIntExtra("from_alarm", -1) != -1) {
            window.addFlags(
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
            )
        }
    }

    private fun readWidgetIntent(intent: Intent?) {
        intent?.let {
            widgetTimerMode = it.getStringExtra("widget_timer_mode")
            widgetTimerDuration = if (it.hasExtra("widget_timer_duration")) {
                it.getIntExtra("widget_timer_duration", 0)
            } else {
                null
            }
            widgetAction = it.getStringExtra("widget_action")
            widgetStatsPeriod = it.getStringExtra("widget_stats_period")
        }
    }

    companion object {
        private const val TAG = "MainActivity"
        private const val DND_PREFS = "dnd_restore_prefs"
        private const val KEY_SAVED_FILTER = "saved_filter"
        private const val KEY_SAVED_CATEGORIES = "saved_categories"
    }

    private fun getDndStatusMap(): Map<String, Any?> {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager

        val filter = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            nm.currentInterruptionFilter
        } else {
            NotificationManager.INTERRUPTION_FILTER_ALL
        }

        val filterName = when (filter) {
            NotificationManager.INTERRUPTION_FILTER_ALL -> "all"
            NotificationManager.INTERRUPTION_FILTER_PRIORITY -> "priority"
            NotificationManager.INTERRUPTION_FILTER_NONE -> "none"
            NotificationManager.INTERRUPTION_FILTER_ALARMS -> "alarms"
            else -> "unknown"
        }

        val hasPolicyAccess = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            nm.isNotificationPolicyAccessGranted
        } else {
            true
        }

        val alarmsAllowedInDnd: Boolean? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            when (filter) {
                NotificationManager.INTERRUPTION_FILTER_ALL,
                NotificationManager.INTERRUPTION_FILTER_ALARMS -> true
                NotificationManager.INTERRUPTION_FILTER_NONE -> false
                NotificationManager.INTERRUPTION_FILTER_PRIORITY -> {
                    try {
                        (nm.notificationPolicy.priorityCategories and
                            NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS) != 0
                    } catch (_: SecurityException) {
                        null
                    } catch (_: Exception) {
                        null
                    }
                }
                else -> null
            }
        } else {
            true
        }

        val areNotificationsEnabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            nm.areNotificationsEnabled()
        } else {
            true
        }

        return mapOf(
            "isDndActive" to (filter != NotificationManager.INTERRUPTION_FILTER_ALL),
            "interruptionFilter" to filterName,
            "alarmsAllowedInDnd" to alarmsAllowedInDnd,
            "hasPolicyAccess" to hasPolicyAccess,
            "areNotificationsEnabled" to areNotificationsEnabled,
            "alarmVolume" to am.getStreamVolume(AudioManager.STREAM_ALARM),
            "alarmMaxVolume" to am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        )
    }

    private fun openDndSettings() {
        val candidates = listOf(
            Intent("android.settings.ZEN_MODE_PRIORITY_SETTINGS"),
            Intent("android.settings.ZEN_MODE_SETTINGS"),
            Intent(Settings.ACTION_SOUND_SETTINGS),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
        )
        for (candidate in candidates) {
            try {
                startActivity(candidate)
                return
            } catch (_: Exception) {}
        }
    }

    private fun openSoundSettings() {
        try {
            startActivity(Intent(Settings.ACTION_SOUND_SETTINGS))
        } catch (_: Exception) {
            openAppDetailsSettings()
        }
    }

    private fun openAppNotificationSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
                startActivity(intent)
                return
            } catch (_: Exception) {}
        }
        openAppDetailsSettings()
    }

    private fun openAppDetailsSettings() {
        try {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            )
        } catch (_: Exception) {}
    }

    private fun requestDndPolicyAccess() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                return
            } catch (_: Exception) {}
        }
        openAppDetailsSettings()
    }

    private fun buildPolicyWithCategories(
        base: NotificationManager.Policy,
        categories: Int
    ): NotificationManager.Policy {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            NotificationManager.Policy(
                categories,
                base.priorityCallSenders,
                base.priorityMessageSenders,
                base.suppressedVisualEffects,
                base.priorityConversationSenders
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            NotificationManager.Policy(
                categories,
                base.priorityCallSenders,
                base.priorityMessageSenders,
                base.suppressedVisualEffects
            )
        } else {
            @Suppress("DEPRECATION")
            NotificationManager.Policy(
                categories,
                base.priorityCallSenders,
                base.priorityMessageSenders
            )
        }
    }

    private fun prepareDndForSession(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) return false

        val prefs = getSharedPreferences(DND_PREFS, Context.MODE_PRIVATE)
        if (prefs.contains(KEY_SAVED_FILTER)) return false

        return try {
            when (nm.currentInterruptionFilter) {
                NotificationManager.INTERRUPTION_FILTER_NONE -> {
                    prefs.edit().putInt(KEY_SAVED_FILTER, NotificationManager.INTERRUPTION_FILTER_NONE).apply()
                    nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALARMS)
                    true
                }
                NotificationManager.INTERRUPTION_FILTER_PRIORITY -> {
                    val policy = nm.notificationPolicy
                    val hasAlarmCategory = (policy.priorityCategories and
                        NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS) != 0
                    if (!hasAlarmCategory) {
                        prefs.edit()
                            .putInt(KEY_SAVED_FILTER, NotificationManager.INTERRUPTION_FILTER_PRIORITY)
                            .putInt(KEY_SAVED_CATEGORIES, policy.priorityCategories)
                            .apply()
                        nm.notificationPolicy = buildPolicyWithCategories(
                            policy,
                            policy.priorityCategories or NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS
                        )
                        true
                    } else {
                        false
                    }
                }
                else -> false
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to prepare DND for session", e)
            false
        }
    }

    private fun restoreDndAfterSession() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val prefs = getSharedPreferences(DND_PREFS, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_SAVED_FILTER)) return

        val savedFilter = prefs.getInt(KEY_SAVED_FILTER, -1)
        val savedCategories = prefs.getInt(KEY_SAVED_CATEGORIES, -1)
        prefs.edit().clear().apply()

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) return

        try {
            if (savedFilter == NotificationManager.INTERRUPTION_FILTER_NONE &&
                nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALARMS
            ) {
                nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_NONE)
            } else if (savedFilter == NotificationManager.INTERRUPTION_FILTER_PRIORITY &&
                savedCategories != -1 &&
                nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_PRIORITY
            ) {
                val policy = nm.notificationPolicy
                nm.notificationPolicy = buildPolicyWithCategories(policy, savedCategories)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to restore DND after session", e)
        }
    }
}
