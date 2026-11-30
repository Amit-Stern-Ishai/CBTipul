# תרגולי חשיפה — stage progress contract gap

Status: **synthetic UI only, not connected to production**. No SQL, RPC, Edge Function, push or live navigation changes. Existing attempt history and access checks remain intact. Preview data is in memory and labeled as test data. No server confirmation or cross-device behavior is claimed.

## Evidence inspected

- `web/src/data/exposure-attempts.ts`: `attemptRequest`, `listAttempts`, `loadAttempt` use attempt IDs and independent situation/before/after revisions.
- `ios/ExposureAttempts.swift`: `PracticeRequest`, `PracticeRecord`; Android `data/ExposureAttemptsService.kt`, `ExposureAttempts.kt`: same attempt contract.
- Available downloaded source `/Users/amitishai/Downloads/patient-exposure-attempts.ts`, line 106 accepts only list, load, hierarchy_options, save_situation, save_before, save_after. Line 116 calls private `patient_exposure_attempt_service` as service role with authenticated user context. This local file is not verification of the deployed revision.
- `/Users/amitishai/Downloads/patient-exposure-hierarchy-v2.ts`: saved items have stable IDs and ordered arrays. It does not define stage form submission, current-stage selection or practice logs.
- iOS `AppNotification.swift` / `NotificationRouter.swift` and Android `data/AppNotification.kt` / notification routing have no exposure-stage notification type/route contract. Existing generic resource IDs do not establish a stage target or deduplication rule.
- `exposure_practice` assignment and `set_patient_exposure_practice_enabled` remain the access gate; `exposure_hierarchy` is separate. New preview never substitutes fixture access for a live account.

Missing production evidence: deployed Edge Function revisions; SQL definition, grants and transactions for `patient_exposure_attempt_service`; stage storage/RLS (if any); current-stage write authorization; practice uniqueness and undo; notification outbox/trigger/dispatch definitions. No real clinical data or backend settings were accessed.

## Required new contract (proposal for backend agreement, not implemented)

The backend team must confirm endpoint/operation names before client integration. Suggested single signed-in `patient-exposure-progress` interface below. Therapist includes `patient_id`; Patient Mode omits it. Server derives role/user/link/assignment/entitlement; a client role is never trusted.

### Read progress
`{action:"load_progress", patient_id?:UUID}` →
```
{
  patient_id: UUID,
  hierarchy_revision: opaque,
  progress_revision: opaque,
  current_stage_id: UUID|null,
  stages: [{stage_id:UUID, situation:string, difficulty:integer|null,
    before:{revision:opaque|null, submitted_at:timestamp|null},
    after:{revision:opaque|null, submitted_at:timestamp|null},
    practice_count:integer}]
}
```
Return all stages in saved hierarchy order, including zero and null difficulty distinctly. Stable stage IDs, not indexes, own forms/logs. Specify archival behavior when an item is removed: past progress must not be reassigned or deleted implicitly. Missing/archived notification targets return an explicit unavailable state. Never substitute current stage.

### Stage details and forms
`{action:"load_stage", stage_id, patient_id?:UUID}` returns the exact stage with the existing Before/After documents (same fields/meaning), independent revisions, first-submitted timestamps, and dated practice records with pagination/cursor. One Before and one After per patient+stage, enforced uniquely server-side.

`{action:"save_before"|"save_after", stage_id, expected_revision:null|opaque, document:<existing form>, patient_id?:UUID}` updates a draft only and returns the authoritative stage/revision. Partial saves allowed. 409 revision_conflict preserves client edits; no overwrite retry.

`{action:"submit_before"|"submit_after", stage_id, expected_revision:opaque, operation_id:UUID, patient_id?:UUID}` marks the first submission only. Completion validation must be defined explicitly; **presence of a partial document is not proof of completion**. Subsequent edits/submissions must not create first-submission notifications again. After may be submitted after one practice, with no repetition target. Define how already-submitted forms are edited without re-notification. Save does not submit.

### Current stage (therapist only)
`{action:"set_current_stage", stage_id:UUID|null, expected_revision:<progress revision>, patient_id:UUID}` returns confirmed progress. Server checks ownership/full entitlement and current saved hierarchy membership atomically. Patient call →403. No count/After trigger changes current stage.

### Practice and exact undo
`{action:"log_practice", stage_id, practice_id:<client-stable UUID>, practiced_at:<date/time>, patient_id?:UUID}` → authoritative stage/count and exact log ID. Enforce idempotency by account/patient+practice ID; retry returns the same record, never increments twice. Patient logs only current stage, with assignment and Before-submission checks server-side. Define date/time/timezone semantics.

On a lost response the client must read that operation/log ID (or retry the same idempotent request), not allocate another ID. Return full authoritative count; never show optimistic counts as server-confirmed.

`{action:"undo_practice", stage_id, practice_id, patient_id?:UUID}` removes/revokes **only that record** idempotently and returns count. Define undo permission/time window; avoid undoing unrelated records when another device logs. Retain an idempotency tombstone so a delayed log retry cannot resurrect an undone record.

### Notifications / push boundary
Generic event types needed (names proposed): exposure_before_submitted, exposure_practice_logged, exposure_after_submitted. Payload requires notification ID, patient_id, **stage_id**, resource_type, resource_id (form or practice), and form part if relevant. No clinical text or difficulty in push. Inbox and push must share the same exact-stage route, including cold start; routing waits for authentication/authorization and does not depend on current_stage_id.

Create one inbox/outbox event transactionally with first *patient* Before submission, each new patient practice ID, first *patient* After submission. No notification on draft save, edit, duplicate operation or therapist action. Confirm undo semantics for an already-delivered notification. Push delivery remains separate from inbox creation and needs dispatch/deduplication evidence.

## Migration decisions required

Older data allows many attempt forms linked to one hierarchy item and free-text attempts. Do not silently select a winner or collapse records. Backend/product must specify migration or read-only legacy history and how an existing form is selected for a stage. Removed hierarchy items need a stable historical record policy. The preview does not migrate any data.

## Preview entry points

- iOS Debug launch `-ExposureProgressReview`; add `-PatientPreview` for patient role. `EXPOSURE_STATE`: empty, none, new, before, practices (default), after. `EXPOSURE_STAGE`: stable saved stage UUID to simulate an exact notification target.
- Android Debug launch extra `exposure_progress_review=true`, `patient_preview=true` optionally; `exposure_state` and `exposure_stage` as above. Release cannot enter this preview.
- Web development server `/app/exposure-progress-preview.html?state=practices`; optional `role=patient` visual fixture or `shared=1`, and `stage=<UUID>`. This HTML is not a production build entry; rendering additionally requires Vite DEV. No account details or patient navigation in shared preview.
- First stage UUID ends `0001`, current second ends `0002`, through `0005`; prefix `00000000-0000-4000-8000-`.

New-stage free text is allowed only in the explicit hierarchy-creation fixture and produces a saved synthetic hierarchy UUID before selection. No free-text practice/attempt creation exists in the progress flow. Existing live attempt creation remains unchanged pending backend replacement.

## Verification (2026-11-30)

- Web production build passed (existing chunk-size advisory). Three model tests and three browser tests passed using synthetic fixtures only. Browser checks cover empty/no-current, Before draft and completion, first practice enabling After, prior exact-stage selection, patient selection restrictions, specific undo, lost-response recheck without double counting, and narrow/shared layouts.
- Android debug build and two model tests passed. Visually inspected the fixture on an Android emulator, including therapist and patient After-completed states. No physical-phone or live-backend verification.
- iOS simulator app build, two model tests, and two UI tests passed. UI checks cover logging/undo, opening the reused form without new-attempt controls, patient no-current state, and prior-stage targeting. The test runner emitted a non-fatal simulator-diagnostics collection warning after successful tests.
- Model tests cover stable UUID ownership across reorder, null versus 0 difficulty, idempotent log IDs, exact undo, therapist-only selection, and no automatic advance.
- Captures are in `outputs/exposure-progress/`: iOS/Android therapist, Android patient After, web therapist/shared/narrow.
- All mutations here are in-memory simulations, not server confirmations. Native previews do not simulate transport failures; the web preview has `failure=lost` for recovery testing. No live access/assignment enforcement, cross-device persistence, notification creation/push delivery, or cold-start production notification routing was verified. Exact-stage fixture routing is not proof of production push support.
- Full tablet, accessibility text-size, and dark-appearance coverage remains for integration. This preview is not a shipping claim.
