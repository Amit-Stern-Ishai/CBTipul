package com.cbtipul.app

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.ui.Modifier
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.cbtipul.app.data.NotificationIntent
import com.cbtipul.app.invite.InvitationLink
import com.cbtipul.app.settings.AppAppearance
import com.cbtipul.app.settings.AppTextSize
import com.cbtipul.app.ui.RootScreen
import com.cbtipul.app.ui.theme.CbTipulTheme
import com.cbtipul.app.ui.theme.Theme
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        incomingStart = com.cbtipul.app.telemetry.TelemetryPlatform.activityStart(savedInstanceState != null)
        enableEdgeToEdge()
        handleIncomingIntent(intent)
        val preferences = (application as CbTipulApp).preferences
        setContent {
            val textSize by preferences.textSize.collectAsStateWithLifecycle(
                initialValue = AppTextSize.System,
            )
            val appearance by preferences.appearance.collectAsStateWithLifecycle(
                initialValue = AppAppearance.Dark,
            )
            CbTipulTheme(appearance = appearance, textSize = textSize) {
                // Own and consume system-bar, cutout and keyboard insets once.
                // Nested Scaffolds then measure their bars inside this safe viewport.
                Box(Modifier.fillMaxSize().background(Theme.colors.base).safeDrawingPadding()) {
                    if(BuildConfig.DEBUG&&intent.getBooleanExtra("exposure_progress_review",false)) { com.cbtipul.app.ui.patients.ExposureProgressPreview(application as CbTipulApp,intent.getBooleanExtra("patient_preview",false),intent.getStringExtra("exposure_state")?:"practices",intent.getStringExtra("exposure_stage")) } else if(BuildConfig.DEBUG&&intent.getBooleanExtra("exposure_practice_review",false)) { com.cbtipul.app.ui.patients.ExposureAttemptsDialog(application as CbTipulApp,"11111111-1111-4111-8111-111111111111",review=true){finish()} } else if(BuildConfig.DEBUG&&intent.getBooleanExtra("exposure_review",false)) { com.cbtipul.app.ui.patients.ExposureHierarchyDialog(application as CbTipulApp,"11111111-1111-4111-8111-111111111111",review=true,reviewEditing=intent.getBooleanExtra("exposure_editing",false)){finish()} } else com.cbtipul.app.ui.AppVersionGate((application as CbTipulApp).appVersion) { RootScreen() }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        lifecycleScope.launch { (application as CbTipulApp).patientRepository.nameSync.refresh() }
    }

    private var incomingStart = com.cbtipul.app.telemetry.Start.cold
    override fun onNewIntent(intent: Intent) {
        incomingStart = com.cbtipul.app.telemetry.Start.warm
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        handleAuthIntent(intent)
        handleInvitationIntent(intent)
        handleNotificationIntent(intent)
    }

    private fun handleNotificationIntent(intent: Intent?) {
        val payload = NotificationIntent.payload(intent) ?: return
        com.cbtipul.app.telemetry.PushObservation.record(com.cbtipul.app.telemetry.Stage.opened,com.cbtipul.app.telemetry.PushObservation.type(payload.type))
        NotificationIntent.clear(intent)
        (application as CbTipulApp).pendingDestinations.offer(payload)
    }

    private fun handleAuthIntent(intent: Intent?) {
        val app = application as CbTipulApp
        val message = getString(R.string.verification_failed_error)
        val data = intent?.data ?: return
        if (data.scheme != "cbtipul" || data.host !in setOf("auth-callback", "password-reset")) return
        val callbackIntent = Intent().setData(data)
        intent.data = null // Do not replay the credential URL on activity recreation.
        app.applicationScope.launch {
            app.authRepository.handleAuthIntent(callbackIntent, message)
        }
    }

    private fun handleInvitationIntent(intent: Intent?) {
        val token = InvitationLink.tokenFrom(intent?.data) ?: return
        val app = application as CbTipulApp
        intent?.data = null // Consume the token URL; do not replay it on recreation.
        app.authRepository.cancelGoogleSignIn()
        app.invitationFlow.start(token, start=incomingStart)
    }
}
