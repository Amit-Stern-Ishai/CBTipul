# חשיפות — לפני ואחרי

Implemented in the current working tree (2026-11-29), without backend changes.

## Client flow
- `patient-exposure-attempts`: list with cursor exhaustion; load; hierarchy_options; save_situation / save_before / save_after.
- Therapist bodies include the selected patient_id; mobile Patient Mode bodies omit it.
- A new UUID is allocated on explicit New attempt. Situation is saved before either form; each part uses its own last confirmed revision. Repetitions never reuse another attempt ID.
- Hierarchy selection snapshots text and the item ID. Free writing explicitly clears the link. Loading old attempts never reloads their text from the hierarchy.
- Existing parts open as readable content; missing parts open for editing. Changing part/attempt or leaving asks before discarding edits. After shows saved Before references without copying them into the answer fields.
- Unknown first-save result blocks another save until list/load checks the same UUID. Absent UUID permits an explicit same-ID retry. A found record is loaded with a recoverable local draft copy.
- Revision conflicts preserve the local draft; reload keeps a local backup that can be restored for reconciliation. Hierarchy changes require refreshed selection.
- Manual work only: no AI, publication, notifications, or background writes added.

## Access
- Therapist Actions reuses ExposureAccessRow with practice=true. It reads `patient_assignments.type = exposure_practice`, writes `set_patient_exposure_practice_enabled`, and reads back before updating the toggle. The hierarchy toggle remains separate.
- Both mobile assignment readers already decode unknown type strings without filtering. `isExposurePractice` makes this activity ongoing and opens the same forms with no patient_id.
- Patient foreground checks revalidate access through list. Denial hides content while keeping unsaved edits in memory. Server authorization remains authoritative.
- Web private patient and session-sharing routes use the same component and draft. Sharing retains the established private-data boundary.

## Verification
- iOS simulator build and 3 Swift contract tests pass. UI test passes on network-free synthetic preview: reading, edit/cancel, 0%, missing After, partial After save and return to reading. The UI target needs command-only SUPPORTED_PLATFORMS='iphoneos iphonesimulator'; project settings unchanged.
- Android debug build and 3 contract tests pass. Emulator visual checks cover reading, edit/cancel, native date and existing diary controls, missing After, saved Before references, and a partial After save returning to reading. The final bottom clearance keeps Save above the system navigation area. These use the debug-only network-free preview, not Supabase.
- Web build/typecheck, 3 unit tests and 5 mocked browser cases pass. Cases cover free text/link clearing, hierarchy snapshot/refresh, paired partial saves, repeated attempts, pagination, both lost-create cases, conflict recovery, shared privacy, and access-denied/retry retaining history. Laptop, 390px responsive, and laptop-render scaled to 390px phone-viewing screenshots are in outputs/exposure-practice.
- No live requests or writes were performed. No physical Android device was connected. Backend clearing of pending activity requests, actual disable/re-enable preservation, and therapist↔patient cross-device edits still require disposable linked accounts.

## Live checklist
1. Save a linked and a free-text situation; repeat the linked situation and confirm distinct attempts.
2. Save partial Before including 0%; save After while Before remains incomplete; verify both roles see the same edits.
3. Enable חשיפות from Actions while the patient has a pending activity request; refresh Patient Mode and confirm the request is cleared and activity appears.
4. Disable while the patient is viewing/editing; resume/refresh and verify denial. Re-enable and verify history is unchanged.
5. Rename/remove a hierarchy item: old attempts retain the snapshot. Confirm a stale selection prompts reselection.
6. Save concurrent edits from two devices; confirm 409 preserves edits and reload/reconciliation uses only the conflicted part’s revision.

## Files
- iOS: ExposureAttempts.swift, ExposureAttemptsView.swift; existing Actions/PatientMode/assignment integration.
- Android: data/ExposureAttempts.kt, ExposureAttemptsService.kt, ui/patients/ExposureAttemptsDialog.kt; existing Actions/PatientMode/assignment integration.
- Web: data/exposure-attempts.ts, workspace/ExposureAttempts.tsx; existing patient/share routing and exported diary thinking-error control.
- The PDF challenging questions are optional help only. No additional document fields were introduced.
