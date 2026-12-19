package com.trace.app

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Haptic feedback through the vibrator itself. The view-based haptics that
 * Flutter's HapticFeedback uses are switched off or softened on many phones,
 * which made the app's feedback silent. The person's choice still wins: from
 * Android 13 the effect is played with the touch usage, so Vibration & haptics
 * > Touch feedback applies; before that the same setting is read here and
 * nothing is played when it is off (the call still counts as handled, so Dart
 * does not fall back to Flutter's haptics). The master vibration setting
 * applies too.
 */
class HapticsChannel(private val context: Context) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "expense_companion/haptics").setMethodCallHandler { call, result ->
            if (call.method != "play") return@setMethodCallHandler result.notImplemented()
            val played = runCatching { play(call.arguments as? String ?: "select") }.getOrDefault(false)
            // False tells Dart to use Flutter's haptics instead.
            if (played) result.success(null) else result.error("unavailable", "No vibrator", null)
        }
    }

    private fun vibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    private fun play(kind: String): Boolean {
        val v = vibrator() ?: return false
        if (!v.hasVibrator()) return false
        val sdk = Build.VERSION.SDK_INT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // The system's Touch feedback setting applies to the touch usage.
            vibrateAsTouch(v, effectFor(kind, sdk))
            return true
        }
        val setting = Settings.System.getInt(
            context.contentResolver,
            Settings.System.HAPTIC_FEEDBACK_ENABLED,
            1,
        )
        // Touch feedback off: handled, but silent.
        if (!touchFeedbackOn(setting)) return true
        v.vibrate(effectFor(kind, sdk))
        return true
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun vibrateAsTouch(v: Vibrator, effect: VibrationEffect) {
        v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
    }

    companion object {
        /** `HAPTIC_FEEDBACK_ENABLED`: 0 is off, anything else on. */
        fun touchFeedbackOn(setting: Int): Boolean = setting != 0

        /** Predefined effects from Android 10; a short pulse before that. [sdk] is checked here, so lint cannot see it. */
        @SuppressLint("NewApi")
        fun effectFor(kind: String, sdk: Int): VibrationEffect =
            if (sdk >= Build.VERSION_CODES.Q) {
                VibrationEffect.createPredefined(
                    when (kind) {
                        "select" -> VibrationEffect.EFFECT_TICK
                        "success" -> VibrationEffect.EFFECT_CLICK
                        else -> VibrationEffect.EFFECT_HEAVY_CLICK
                    },
                )
            } else {
                VibrationEffect.createOneShot(
                    when (kind) {
                        "select" -> 8L
                        "success" -> 16L
                        else -> 30L
                    },
                    VibrationEffect.DEFAULT_AMPLITUDE,
                )
            }
    }
}
