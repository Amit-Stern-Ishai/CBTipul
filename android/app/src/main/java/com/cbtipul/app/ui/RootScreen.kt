package com.cbtipul.app.ui

import androidx.compose.material3.Text

import android.Manifest
import android.app.Activity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.R
import com.cbtipul.app.auth.AuthSession
import com.cbtipul.app.auth.AuthViewModel
import com.cbtipul.app.debug.InviteDebugLog
import com.cbtipul.app.data.AnonymousPatientDestination
import com.cbtipul.app.data.AppRootDestination
import com.cbtipul.app.data.AppRootRouting
import com.cbtipul.app.data.PatientDiaryOneSubmitError
import com.cbtipul.app.ui.auth.AuthScreen
import com.cbtipul.app.ui.auth.NewPasswordSheet
import com.cbtipul.app.ui.invite.InvitationFlowScreen
import com.cbtipul.app.ui.legal.AiConsentDialog
import com.cbtipul.app.ui.legal.TermsScreen
import com.cbtipul.app.ui.onboarding.WelcomeOnboardingScreen
import com.cbtipul.app.ui.onboarding.AppIntroductionScreen
import com.cbtipul.app.ui.patient.PatientActivationIncompleteScreen
import com.cbtipul.app.ui.patient.PatientContextRetryScreen
import com.cbtipul.app.ui.patient.PatientModeScreen
import com.cbtipul.app.ui.patient.PatientSettingsScreen
import com.cbtipul.app.ui.patients.MessageOverlay
import com.cbtipul.app.ui.patients.PatientListViewModel
import com.cbtipul.app.ui.settings.SettingsScreen
import com.cbtipul.app.ui.therapist.TherapistRootScreen
import com.cbtipul.app.settings.AppAppearance
import com.cbtipul.app.settings.AppTextSize
import com.cbtipul.app.ui.theme.Theme
import com.cbtipul.app.ui.theme.themedScreen
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch

@Composable
fun RootScreen() {
    val app = LocalContext.current.applicationContext as CbTipulApp
    val authViewModel: AuthViewModel = viewModel(
        factory = AuthViewModel.Factory(app.authRepository, app.preferences, app.patientRepository),
    )
    val claimState = app.appContext.emailClaim?.state?.collectAsStateWithLifecycle()?.value
    val observedSession by authViewModel.session.collectAsStateWithLifecycle()
    val invitationPhase by app.invitationFlow.phase.collectAsStateWithLifecycle()
    val session = app.authRepository.sessionForRouting(observedSession)
    val signedIn = session as? AuthSession.SignedIn
    val entitlement by com.cbtipul.app.data.Entitlements.state.collectAsStateWithLifecycle()
    val entitlementExplanation by com.cbtipul.app.data.Entitlements.explanationVisible.collectAsStateWithLifecycle()
    // AuthRepository owns entitlement identity. Loading/refreshing is not a sign-out.
    val entitlementScope = rememberCoroutineScope()
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_PAUSE) {
        if (!app.invitationFlow.isActive) app.appContext.suspendPatientAccess()
    }
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_RESUME) {
        if (!app.invitationFlow.isActive) app.appContext.suspendPatientAccess()
        entitlementScope.launch { if (!app.invitationFlow.isActive) app.appContext.refreshOnForeground() }
    }
    val isAnonymous = signedIn?.isAnonymous == true
    val isTherapist = signedIn != null && entitlement.identity == signedIn.userId && entitlement.role == com.cbtipul.app.data.AppRole.Therapist
    val therapistIdentity = signedIn?.email?.takeUnless { it.isBlank() } ?: signedIn?.userId
    val invitationActive = invitationPhase !is com.cbtipul.app.data.InvitationPhase.Idle
    val observedContext by app.appContext.current.collectAsStateWithLifecycle()
    val appContext = observedContext.takeIf { app.appContext.boundIdentity == signedIn?.userId }
    val contextLoading by app.appContext.isLoading.collectAsStateWithLifecycle()
    val contextState by app.appContext.loadState.collectAsStateWithLifecycle()
    val accessPresentation = signedIn?.userId?.let {
        com.cbtipul.app.data.accessResolutionPresentation(it, entitlement, contextState)
    }
    val rootDestination = AppRootRouting.destination(
        invitationActive = invitationActive,
        hasSession = signedIn != null,
        isAnonymous = isAnonymous,
        context = appContext,
    )
    val anonymousDestination = AppRootRouting.anonymousDestination(
        context = appContext,
        isLoading = contextLoading || session is AuthSession.Loading || contextState is com.cbtipul.app.data.AppContextLoadState.Unresolved,
    )
    LaunchedEffect(rootDestination, anonymousDestination, signedIn != null, isAnonymous) {
        InviteDebugLog.d("session exists: ${signedIn != null}")
        InviteDebugLog.d("isAnonymous: $isAnonymous")
        InviteDebugLog.d("root destination selected: ${rootDestination.name.lowercase()}")
        if (rootDestination == AppRootDestination.AnonymousPatient) {
            InviteDebugLog.d("anonymous destination: ${anonymousDestination.name.lowercase()}")
            appContext?.let {
                InviteDebugLog.d("get-app-context role: ${it.role.name.lowercase()}")
                InviteDebugLog.d("activation: ${it.activation?.name?.lowercase() ?: "null"}")
            }
        }
    }
    // AppContextSessionCoordinator now refreshes on SDK auth revisions in the
    // application scope, including same-account login and invitation completion.
    val listSession by authViewModel.listSession.collectAsStateWithLifecycle()
    val recovering by authViewModel.isRecoveringPassword.collectAsStateWithLifecycle()
    val callbackError by authViewModel.callbackError.collectAsStateWithLifecycle()
    val ui by authViewModel.ui.collectAsStateWithLifecycle()
    val appleFailure = stringResource(R.string.auth_apple_failed)
    val googleFailure = stringResource(R.string.auth_google_failed)
    val credentialContext = androidx.compose.ui.platform.LocalContext.current
    val appleRevocationNotice by authViewModel.appleRevocationNotice.collectAsStateWithLifecycle()
    if (appleRevocationNotice) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = authViewModel::dismissAppleRevocationNotice,
            text = { Text(stringResource(R.string.auth_apple_manual_revocation)) },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = authViewModel::dismissAppleRevocationNotice) {
                    Text(stringResource(R.string.auth_notice_ok))
                }
            },
        )
    }
    val termsAccepted = remember(therapistIdentity) { mutableStateOf<Boolean?>(null) }
    LaunchedEffect(therapistIdentity) {
        val identity = therapistIdentity
        if (identity == null) {
            termsAccepted.value = null
            return@LaunchedEffect
        }
        app.preferences.hasAcceptedTerms(identity).collect { termsAccepted.value = it }
    }
    val consentPrompt by app.aiConsentStore.promptVisible.collectAsStateWithLifecycle()
    val textSize by app.preferences.textSize.collectAsStateWithLifecycle(AppTextSize.System)
    val appearance by app.preferences.appearance.collectAsStateWithLifecycle(AppAppearance.Dark)
    val aiConsentAccepted by app.aiConsentStore.accepted.collectAsStateWithLifecycle()
    val aiConsentBusy by app.aiConsentStore.busy.collectAsStateWithLifecycle()
    val aiConsentFailed by app.aiConsentStore.failed.collectAsStateWithLifecycle()
    val onboardingHydrated by app.onboardingStore.isHydrated.collectAsStateWithLifecycle()
    val onboardingIdentity by app.onboardingStore.hydratedIdentity.collectAsStateWithLifecycle()
    val shouldShowIntroduction by app.onboardingStore.shouldShowIntroduction.collectAsStateWithLifecycle()
    var reviewIntroduction by rememberSaveable(therapistIdentity) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(therapistIdentity, isTherapist) {
        app.onboardingStore.setActiveUser(therapistIdentity.takeIf { isTherapist })
    }
    LaunchedEffect(signedIn?.userId, isTherapist) {
        app.aiConsentStore.setActiveUser(signedIn?.userId.takeIf { isTherapist })
    }
    var showSettings by remember { mutableStateOf(false) }
    var showPatientSettings by remember { mutableStateOf(false) }
    var showWelcome by remember { mutableStateOf(false) }
    var patientsViewModel by remember { mutableStateOf<PatientListViewModel?>(null) }
    var isDeletingAccount by remember { mutableStateOf(false) }
    var deleteAccountError by remember { mutableStateOf<String?>(null) }
    var isLeavingPatientMode by remember { mutableStateOf(false) }
    var leavePatientError by remember { mutableStateOf<String?>(null) }
    var therapistDisplayName by remember { mutableStateOf<String?>(null) }
    var therapistDisplayNameLoadFailed by remember { mutableStateOf(false) }

    LaunchedEffect(signedIn?.userId, isTherapist) {
        therapistDisplayName = null
        if (!isTherapist) return@LaunchedEffect
        therapistDisplayNameLoadFailed = false
        try {
            therapistDisplayName = app.therapistProfiles.getCurrentProfile()?.displayName
        } catch (_: Exception) {
            therapistDisplayNameLoadFailed = true
        }
    }

    val wantsDemoConsent by app.onboardingStore.wantsDemoConsent.collectAsStateWithLifecycle()
    LaunchedEffect(wantsDemoConsent) {
        if (!wantsDemoConsent) return@LaunchedEffect
        app.onboardingStore.clearDemoConsentRequest()
        // Present above Settings (same as iOS fullScreenCover), then drop Settings under it.
        showWelcome = true
        showSettings = false
    }
    LaunchedEffect(therapistIdentity) {
        if (therapistIdentity == null) {
            showWelcome = false
            patientsViewModel = null
        }
    }

    val notConfigured = stringResource(R.string.supabase_not_configured_error)
    val emailNotConfirmed = stringResource(R.string.email_not_confirmed_error)
    val tooManyRequests = stringResource(R.string.too_many_requests_error)
    val passwordsDontMatch = stringResource(R.string.passwords_dont_match_error)
    val enterEmailFirst = stringResource(R.string.enter_email_first_message)
    val resetSent = stringResource(R.string.password_reset_sent_message)
    val resentMessage = stringResource(R.string.verification_resent_message)
    val diarySubmitFallback = stringResource(R.string.patient_diary_one_submit_error)
    val diaryThoughtsInvalid = stringResource(R.string.diary_one_validation_thought)
    val leaveFailed = stringResource(R.string.patient_leave_mode_failed)
    val activity = androidx.activity.compose.LocalActivity.current
    val notificationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted -> app.pushManager.onNotificationPermissionResult(granted) }
    val pushRegistrationContext = when {
        recovering || invitationActive -> null
        isTherapist &&
            termsAccepted.value == true &&
            onboardingHydrated && onboardingIdentity == therapistIdentity &&
            !shouldShowIntroduction && !reviewIntroduction && !showWelcome -> signedIn?.userId?.let { "therapist-$it" }
        rootDestination == AppRootDestination.AnonymousPatient &&
            anonymousDestination == AnonymousPatientDestination.PatientMode ->
            signedIn?.userId?.let { "patient-$it" }
        else -> null
    }
    LaunchedEffect(pushRegistrationContext) {
        if (pushRegistrationContext == null) return@LaunchedEffect
        val host = activity ?: return@LaunchedEffect
        app.pushManager.startAfterEnteringAuthenticatedMode(host) {
            notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    val versionState by app.appVersion.state.collectAsStateWithLifecycle()
    if (entitlementExplanation) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = com.cbtipul.app.data.Entitlements::dismissExplanation,
            title = { androidx.compose.material3.Text(stringResource(if (entitlement.access == null) R.string.entitlement_access_unverified_title else if (appContext?.role == com.cbtipul.app.data.AppRole.Patient) R.string.entitlement_patient_unavailable else R.string.entitlement_read_only_title)) },
            text = { if (appContext?.role != com.cbtipul.app.data.AppRole.Patient) androidx.compose.material3.Text(stringResource(if (entitlement.localDemo) R.string.entitlement_demo_online_unavailable else if (entitlement.access == null) R.string.entitlement_access_unverified_body else R.string.entitlement_read_only_explanation)) },
            dismissButton = {
                if (entitlement.access == null && !contextLoading) androidx.compose.material3.TextButton(onClick = {
                    entitlementScope.launch { runCatching { app.appContext.getCurrentAppContext() } }
                }) { androidx.compose.material3.Text(stringResource(R.string.retry)) }
            },
            confirmButton = { androidx.compose.material3.TextButton(onClick = com.cbtipul.app.data.Entitlements::dismissExplanation) { androidx.compose.material3.Text(stringResource(R.string.ok)) } },
        )
    }
    val showAccessResolution = signedIn != null && !invitationActive && !recovering && !entitlement.localDemo &&
        appContext?.isIncompletePatient != true && accessPresentation == com.cbtipul.app.data.AccessResolutionPresentation.Retry
    val showReadOnlyNotice = isTherapist && accessPresentation == com.cbtipul.app.data.AccessResolutionPresentation.ReadOnly && !invitationActive
        && !shouldShowIntroduction && !reviewIntroduction && !showWelcome && !entitlement.localDemo
    // Consume these insets at the shared parent so child toolbars don't add them again.
    val noticeInsets = if (showReadOnlyNotice || showAccessResolution) Modifier.windowInsetsPadding(
        WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)
    ) else Modifier
    androidx.compose.foundation.layout.Column(Modifier.fillMaxSize().then(noticeInsets)) {
    if (showAccessResolution) {
        AccessResolutionNotice(contextState) {
            entitlementScope.launch { runCatching { app.appContext.getCurrentAppContext() } }
        }
    }
    if (showReadOnlyNotice) {
        androidx.compose.material3.TextButton(onClick = { com.cbtipul.app.data.Entitlements.allowMutation() }, modifier = Modifier.fillMaxWidth()) {
            androidx.compose.material3.Text(stringResource(R.string.entitlement_read_only_title))
        }
    }
    Box(modifier = Modifier.weight(1f)) {
        when {
            session is AuthSession.Unavailable && !invitationActive -> {
                SessionRecoveryScreen { app.authRepository.retrySessionRestoration() }
            }
            recovering && !invitationActive -> {
                NewPasswordSheet(
                    state = ui,
                    onPasswordChange = authViewModel::updateNewPassword,
                    onConfirmChange = authViewModel::updateNewPasswordConfirm,
                    onSave = {
                        authViewModel.saveNewPassword(
                            notConfigured,
                            emailNotConfirmed,
                            tooManyRequests,
                            passwordsDontMatch,
                        )
                    },
                    onCancel = authViewModel::cancelRecovery,
                )
            }
            session is AuthSession.Loading && !invitationActive -> {
                Box(
                    modifier = Modifier.fillMaxSize().themedScreen(Theme.colors.gold),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(color = Theme.colors.gold)
                }
            }
            rootDestination == AppRootDestination.Invitation -> {
                InvitationFlowScreen(app.invitationFlow)
            }
            !invitationActive && signedIn != null && claimState in setOf(
                com.cbtipul.app.data.EmailInvitationClaim.State.Confirmation,
                com.cbtipul.app.data.EmailInvitationClaim.State.Unavailable,
                com.cbtipul.app.data.EmailInvitationClaim.State.Verification,
                com.cbtipul.app.data.EmailInvitationClaim.State.Failed,
            ) -> {
                androidx.compose.runtime.key(signedIn.userId) { EmailClaimScreen(claimState!!, onRetry = { confirm ->
                    app.appContext.emailClaim?.retry(confirm)
                    entitlementScope.launch { runCatching { app.appContext.getCurrentAppContext() } }
                }, onContinue = {
                    app.appContext.emailClaim?.decline()
                    entitlementScope.launch { runCatching { app.appContext.getCurrentAppContext() } }
                }, onSignOut = { authViewModel.signOut() }, resend = {
                    app.authRepository.resendSignUpConfirmation(signedIn.email.orEmpty())
                }) }
            }
            rootDestination == AppRootDestination.AnonymousPatient -> androidx.compose.runtime.key(signedIn?.userId) {
                when (anonymousDestination) {
                    AnonymousPatientDestination.PatientMode -> {
                        val pending by app.pendingDestinations.pending.collectAsStateWithLifecycle()
                        PatientModeScreen(
                        diaryTwo = app.patientDiaryTwo,
                        diaryThree = app.patientDiaryThree,
                        patientId = appContext?.patientId.orEmpty(),
                        loadAssignments = {
                            app.assignments.patientAssignments(appContext?.patientId)
                        },
                        loadQuestionnaireHistory = { app.patientQuestionnaires.history(appContext?.patientId.orEmpty()) },
                        submitQuestionnaire = { assignmentId, gad7, phq9, interference ->
                            app.assignments.submitPatientQuestionnaire(
                                assignmentId,
                                gad7,
                                phq9,
                                interference,
                            )
                        },
                        submitDiaryOne = { event, automaticThoughts, feelings, behaviour, physicalSymptoms ->
                            try {
                                app.patientDiaryOne.submitEntry(
                                    event,
                                    automaticThoughts,
                                    feelings,
                                    behaviour,
                                    physicalSymptoms,
                                    fallbackMessage = diarySubmitFallback,
                                    invalidThoughtsMessage = diaryThoughtsInvalid,
                                )
                            } catch (error: PatientDiaryOneSubmitError.AccessDenied) {
                                runCatching { app.appContext.getCurrentAppContext() }
                                throw error
                            }
                        },
                        loadDiaryOneHistory = {
                            val patientId = appContext?.patientId
                            if (patientId.isNullOrBlank()) {
                                emptyList()
                            } else {
                                app.patientDiaryOne.loadPatientCreatedEntries(patientId)
                            }
                        },
                        loadMessages = {
                            val patientId = appContext?.patientId
                            if (patientId == null) emptyList() else app.messages.messages(patientId)
                        },
                        loadMessage = { id -> app.messages.message(id) },
                        markMessageRead = { id -> app.messages.markRead(id) },
                        pendingDestination = pending,
                        onConsumePending = { app.pendingDestinations.consume() },
                        onOpenSettings = { showPatientSettings = true },
                    )
                    }
                    AnonymousPatientDestination.Incomplete -> PatientActivationIncompleteScreen(
                        onRetry = { app.appContext.emailClaim?.retry(); scope.launch { runCatching { app.appContext.getCurrentAppContext() } } },
                        onLeaveToTherapistSignIn = {
                            isLeavingPatientMode = true
                            leavePatientError = null
                            scope.launch {
                                try {
                                    app.authRepository.signOutPatientMode()
                                    app.appContext.clear()
                                } catch (_: Exception) {
                                    leavePatientError = leaveFailed
                                } finally {
                                    isLeavingPatientMode = false
                                }
                            }
                        },
                        isLeaving = isLeavingPatientMode,
                    )
                    AnonymousPatientDestination.Loading -> {
                        Box(
                            modifier = Modifier.fillMaxSize().themedScreen(Theme.colors.gold),
                            contentAlignment = Alignment.Center,
                        ) {
                            CircularProgressIndicator(color = Theme.colors.gold)
                        }
                    }
                    AnonymousPatientDestination.Retry -> PatientContextRetryScreen(
                        onRetry = { app.appContext.emailClaim?.retry(); scope.launch { runCatching { app.appContext.getCurrentAppContext() } } },
                        onLeaveToTherapistSignIn = {
                            isLeavingPatientMode = true
                            leavePatientError = null
                            scope.launch {
                                try {
                                    app.authRepository.signOutPatientMode()
                                    app.appContext.clear()
                                } catch (_: Exception) {
                                    leavePatientError = leaveFailed
                                } finally {
                                    isLeavingPatientMode = false
                                }
                            }
                        },
                        isLeaving = isLeavingPatientMode,
                    )
                }
            }
            isTherapist && termsAccepted.value == null -> {
                Box(
                    modifier = Modifier.fillMaxSize().themedScreen(Theme.colors.gold),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(color = Theme.colors.gold)
                }
            }
            isTherapist && termsAccepted.value == false -> {
                TermsScreen(
                    onAgree = {
                        val identity = therapistIdentity ?: return@TermsScreen
                        scope.launch { authViewModel.acceptTerms(identity) }
                    },
                )
            }
            isTherapist && termsAccepted.value == true -> {
                val listVm: PatientListViewModel = viewModel(
                    key = "$therapistIdentity-$listSession",
                    factory = PatientListViewModel.Factory(app.patientRepository, app.onboardingStore),
                )
                SideEffect { patientsViewModel = listVm }

                when {
                    !onboardingHydrated || onboardingIdentity != therapistIdentity -> {
                        Box(
                            modifier = Modifier.fillMaxSize().themedScreen(Theme.colors.gold),
                            contentAlignment = Alignment.Center,
                        ) {
                            CircularProgressIndicator(color = Theme.colors.gold)
                        }
                    }
                    shouldShowIntroduction -> {
                        AppIntroductionScreen(
                            onTrySample = {
                                scope.launch {
                                    listVm.startDemoTour().join()
                                    app.onboardingStore.completeIntroduction()
                                }
                            },
                            onContinue = { scope.launch { app.onboardingStore.completeIntroduction() } },
                        )
                    }
                    !app.patientRepository.isDemoMode.collectAsStateWithLifecycle().value &&
                        !com.cbtipul.app.data.Entitlements.state.collectAsStateWithLifecycle().value.localDemo &&
                        app.patientRepository.nameSync.state.collectAsStateWithLifecycle().value.requiresPreparation -> {
                        com.cbtipul.app.ui.patients.PatientNamePreparationScreen(app.patientRepository.nameSync)
                    }
                    !app.patientRepository.isDemoMode.collectAsStateWithLifecycle().value &&
                        !com.cbtipul.app.data.Entitlements.state.collectAsStateWithLifecycle().value.localDemo &&
                        app.patientRepository.nameSync.state.collectAsStateWithLifecycle().value.needsApproval -> {
                        com.cbtipul.app.ui.patients.PatientNameMigrationScreen(
                            sync=app.patientRepository.nameSync,
                            contextKey="${app.authRepository.currentUserId()}-${com.cbtipul.app.data.Entitlements.state.collectAsStateWithLifecycle().value.role}",
                        )
                    }
                    else -> {
                        TherapistRootScreen(
                            viewModel = listVm,
                            onCloseSettingsOverlay = { showSettings = false },
                            settingsContent = {
                                val isDemoMode by listVm.isDemoMode.collectAsStateWithLifecycle()
                                SettingsScreen(
                                    isDemoMode = isDemoMode,
                                    onExitDemoMode = { listVm.exitDemoMode() },
                                    email = signedIn?.email,
                                    textSize = textSize,
                                    appearance = appearance,
                                    onAppearance = { value -> scope.launch { app.preferences.setAppearance(value) } },
                                    aiConsentAccepted = aiConsentAccepted,
                                    displayName = therapistDisplayName,
                                    displayNameLoadFailed = therapistDisplayNameLoadFailed,
                                    isDeleting = isDeletingAccount,
                                    deleteError = deleteAccountError,
                                    onTextSize = { value -> scope.launch { app.preferences.setTextSize(value) } },
                                    onSignOut = {
                                        authViewModel.signOut()
                                        showSettings = false
                                    },
                                    onLoadDisplayName = {
                                        try {
                                            val loaded = app.therapistProfiles.getCurrentProfile()?.displayName
                                            therapistDisplayName = loaded
                                            therapistDisplayNameLoadFailed = false
                                            loaded
                                        } catch (_: Exception) {
                                            therapistDisplayNameLoadFailed = true
                                            throw IllegalStateException("display_name_load_failed")
                                        }
                                    },
                                    onSaveDisplayName = { name ->
                                        therapistDisplayName = app.therapistProfiles.saveDisplayName(name).displayName
                                        therapistDisplayNameLoadFailed = false
                                    },
                                    onDeleteAccount = {
                                        isDeletingAccount = true
                                        deleteAccountError = null
                                        authViewModel.deleteAccount(
                                            notConfigured,
                                            emailNotConfirmed,
                                            tooManyRequests,
                                            onSuccess = {
                                                isDeletingAccount = false
                                                showSettings = false
                                            },
                                            onError = { message ->
                                                isDeletingAccount = false
                                                deleteAccountError = message
                                            },
                                        )
                                    },
                                    onClearDeleteError = { deleteAccountError = null },
                                    onGettingStartedGuide = {
                                        app.onboardingStore.requestDemoConsent()
                                    },
                                    onReviewIntroduction = { reviewIntroduction = true },
                                    onDone = {},
                                    showCloseButton = false,
                                )
                            },
                        )
                    }
                }
            }
            else -> {
                AuthScreen(
                    state = ui,
                    callbackError = callbackError,
                    onEmailChange = authViewModel::updateEmail,
                    onPasswordChange = authViewModel::updatePassword,
                    onConfirmPasswordChange = authViewModel::updateConfirmPassword,
                    onModeChange = authViewModel::setMode,
                    onSubmit = {
                        authViewModel.submit(notConfigured, emailNotConfirmed, tooManyRequests, passwordsDontMatch)
                    },
                    onForgotPassword = {
                        authViewModel.forgotPassword(
                            notConfigured,
                            emailNotConfirmed,
                            tooManyRequests,
                            enterEmailFirst,
                            resetSent,
                        )
                    },
                    onResend = {
                        authViewModel.resendVerification(
                            notConfigured,
                            emailNotConfirmed,
                            tooManyRequests,
                            resentMessage,
                        )
                    },
                    onBackToSignIn = authViewModel::backToSignIn,
                    onGoogleSignIn = {
                        authViewModel.signInGoogle(googleFailure) { nonce ->
                            com.cbtipul.app.auth.NativeGoogleSignIn.token(credentialContext, nonce)
                        }
                    },
                    onCancelGoogleSignIn = authViewModel::cancelGoogleSignIn,
                    onAppleSignIn = {
                        authViewModel.signInApple(appleFailure) { url ->
                            androidx.browser.customtabs.CustomTabsIntent.Builder().build()
                                .launchUrl(credentialContext, android.net.Uri.parse(url))
                        }
                    },
                )
            }
        }

        if (consentPrompt && !recovering && isTherapist) {
            AiConsentDialog(
                busy = aiConsentBusy, failed = aiConsentFailed,
                onAccept = { scope.launch { app.aiConsentStore.accept() } },
                onDecline = { scope.launch { app.aiConsentStore.decline() } },
            )
        }

        if (leavePatientError != null && !showPatientSettings) {
            MessageOverlay(
                visible = true,
                title = leaveFailed,
                message = leavePatientError.orEmpty(),
                onDismiss = { leavePatientError = null },
            )
        }

        if (showPatientSettings) {
            PatientSettingsScreen(
                accountEmail = signedIn?.email,
                isAnonymousAccount = signedIn?.isAnonymous != false,
                textSize = textSize,
                appearance = appearance,
                onTextSize = { value -> scope.launch { app.preferences.setTextSize(value) } },
                onAppearance = { value -> scope.launch { app.preferences.setAppearance(value) } },
                isLeaving = isLeavingPatientMode,
                leaveError = leavePatientError,
                onLeavePatientMode = {
                    isLeavingPatientMode = true
                    leavePatientError = null
                    scope.launch {
                        try {
                            app.authRepository.signOutPatientMode()
                            app.appContext.clear()
                            showPatientSettings = false
                        } catch (_: Exception) {
                            leavePatientError = leaveFailed
                        } finally {
                            isLeavingPatientMode = false
                        }
                    }
                },
                onDeleted = { showPatientSettings = false; leavePatientError = null },
                onClearLeaveError = { leavePatientError = null },
                onDone = { showPatientSettings = false },
            )
        }

        if (showSettings) {
            val demoModeFlow = remember(patientsViewModel) { patientsViewModel?.isDemoMode ?: flowOf(false) }
            val isDemoMode by demoModeFlow.collectAsStateWithLifecycle(initialValue = false)
            SettingsScreen(
                isDemoMode = isDemoMode,
                onExitDemoMode = { patientsViewModel?.exitDemoMode() },
                email = signedIn?.email,
                textSize = textSize,
                appearance = appearance,
                onAppearance = { value -> scope.launch { app.preferences.setAppearance(value) } },
                aiConsentAccepted = aiConsentAccepted,
                displayName = therapistDisplayName,
                displayNameLoadFailed = therapistDisplayNameLoadFailed,
                isDeleting = isDeletingAccount,
                deleteError = deleteAccountError,
                onTextSize = { value -> scope.launch { app.preferences.setTextSize(value) } },
                onSignOut = {
                    authViewModel.signOut()
                    showSettings = false
                },
                onLoadDisplayName = {
                    try {
                        val loaded = app.therapistProfiles.getCurrentProfile()?.displayName
                        therapistDisplayName = loaded
                        therapistDisplayNameLoadFailed = false
                        loaded
                    } catch (_: Exception) {
                        therapistDisplayNameLoadFailed = true
                        throw IllegalStateException("display_name_load_failed")
                    }
                },
                onSaveDisplayName = { name ->
                    therapistDisplayName = app.therapistProfiles.saveDisplayName(name).displayName
                    therapistDisplayNameLoadFailed = false
                },
                onDeleteAccount = {
                    isDeletingAccount = true
                    deleteAccountError = null
                    authViewModel.deleteAccount(
                        notConfigured,
                        emailNotConfirmed,
                        tooManyRequests,
                        onSuccess = {
                            isDeletingAccount = false
                            showSettings = false
                        },
                        onError = { message ->
                            isDeletingAccount = false
                            deleteAccountError = message
                        },
                    )
                },
                onClearDeleteError = { deleteAccountError = null },
                onGettingStartedGuide = {
                    // RootScreen presents welcome and closes Settings under it.
                    app.onboardingStore.requestDemoConsent()
                },
                onReviewIntroduction = { reviewIntroduction = true },
                onDone = { showSettings = false },
            )
        }

        if (showWelcome) {
            val vm = patientsViewModel
            WelcomeOnboardingScreen(
                onStartDemoTour = {
                    vm?.startDemoTour()
                    showWelcome = false
                },
                onSkip = { showWelcome = false },
            )
        }

        if (reviewIntroduction && isTherapist && termsAccepted.value == true && !invitationActive && !recovering) {
            AppIntroductionScreen(
                isReview = true,
                onTrySample = {
                    scope.launch {
                        patientsViewModel?.startDemoTour()?.join()
                        reviewIntroduction = false
                    }
                },
                onContinue = { reviewIntroduction = false },
            )
        }
    }
    if (versionState.optionalVisible && !invitationActive && !recovering && !consentPrompt &&
        !showSettings && !showPatientSettings && !showWelcome && !reviewIntroduction &&
        (pushRegistrationContext != null || session is AuthSession.SignedOut)) {
        AppUpdateNotice(app.appVersion, required = false)
    }
    }

}
