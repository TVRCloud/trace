package app.trace.money

import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode

/**
 * The home screen widget's floating window: Munshi's card over the home screen, on its own Flutter engine that
 * starts at `munshiQuick` (`lib/main.dart`). Transparent, kept out of Recents, and never opens the full app by
 * itself: its "Open app" button does ([MunshiChannel]).
 */
class MunshiQuickActivity : MainActivity() {
    override val isQuickWindow: Boolean = true

    override fun getDartEntrypointFunctionName(): String = "munshiQuick"

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent

    /**
     * The window shows spending, and it is unlocked once. When it stops being visible (screen off, another app, the
     * phone's Settings) it closes, so coming back never shows it without the lock being asked again. The system's own
     * dialogs over it (the microphone permission, the device lock prompt) only pause it, they do not stop it.
     */
    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) finish()
    }
}
