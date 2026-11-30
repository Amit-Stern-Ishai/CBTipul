# CBTipul

## Platform
Native iOS and Android clients, plus a separate therapist web workspace and public website. This design task covers only the native SwiftUI iOS patient detail screen.

## Users and purpose
Hebrew-speaking CBT therapists review patient submissions, maintain patient-level diaries and questionnaires, record treatment sessions, and communicate with patients. Patient names are device-local. Existing clinical terminology and privacy boundaries must be preserved.

## Current task — confirmed
The patient detail redesign should prioritize reviewing new patient activity. The user chose visual concepts before implementation. Keep the treatment goal at the top and preserve every existing action. Do not alter Android, backend contracts, web pages, clinical models, or authentication as part of this redesign.

## Existing capabilities
Patient name and active/inactive status editing; treatment goal editing; new session and session history; patient notes; diaries 1–3; questionnaires and trends; messages; patient invitation/connection and sending; session preparation and AI assistance. Recent submissions are already grouped relative to the latest session. Do not invent clinical summaries, scores, trends, or activity counts.

## Brand and accessibility
Reuse CBTipul navy/gold identity and the current adaptive light/dark Theme tokens. Hebrew RTL, native navigation, Dynamic Type, accessible labels and touch targets. Clinical content must not enter analytics or logs.

## Success
The therapist can identify new submissions, inspect them, and choose the next action without scanning a long undifferentiated menu. No action or existing safety behavior is lost. Review concepts before changing app implementation.


## Current extension — private therapist Intake (2026-11-30)

This ordinary extension adds Intake within each patient's sessions workspace on iOS, Android and web. The earlier iOS redesign scope above remains a historical task record; it does not limit this cross-platform extension. Therapists continue one private Intake per patient across sessions, with partial completion and explicit save. Intake is excluded from Patient Mode and shared views.

The versioned source `web/src/data/intake-template.json` defines exactly 34 question IDs, with matching native templates. Preserve those IDs and clinical wording. Each answer has one of four explicit statuses: `unanswered` (טרם נענה), `answered` (נענה), `follow_up` (לחזור לזה), or `not_applicable` (לא רלוונטי). A partially answered Intake can be saved and resumed; unanswered fields must not imply negative clinical findings.

AI assistance uses a saved session summary and an Intake snapshot to propose changes for therapist review. Proposals remain separate from saved answers until explicitly accepted and saved; fill and append preserve existing content, conflicts require manual resolution, and changes since the snapshot block stale application. Six questions remain manual-only: `treatment_consent`, `patient_words`, `risk_to_self`, `risk_to_others`, `suicidal_thoughts`, and `suicidal_intent_or_plan`. Preserve consent, access controls and clinical privacy; do not send clinical content to analytics or logs.

Reuse the current neutral white/navy/brand-blue interface, existing Rubik typography, Hebrew RTL, platform controls and accessible behavior. This feature introduces no new visual system. Current palette authority is the later palette-balance record in `DESIGN.md` and `assets/brand/palette.json`; earlier design records are retained as history. Desktop and narrow web review captures are `web/test-results/patient-workspace-intake-partial-save-and-append-review/intake-desktop.png` and `intake-narrow.png` in the same directory.


## Current extension — exposure-progress synthetic preview (2026-11-30)

The iOS, Android and web `ExposureProgressPreview` screens demonstrate stage-based exposure practice using labeled, in-memory synthetic data only. Each saved hierarchy item UUID owns exactly one stage, one Before form and one After form, with dated practice logs kept separately. Stages retain the manually saved hierarchy order; the therapist explicitly selects the current stage. Practice counts and After completion never advance it automatically. Existing clinical form wording and the distinction between draft save and submission are preserved.

This is a debug/development preview with no live patient navigation, production persistence, migration or notifications. Production integration is explicitly missing: the existing attempt API does not establish unique stage forms, authorized current-stage selection, idempotent practice logs and exact undo, or exact-stage notification delivery. The proposed contract and unresolved storage, authorization, migration and notification requirements are documented in `docs/exposure-progress-contract.md`; backend agreement and deployed implementation evidence are required before connecting these screens to live accounts.
