#if DEBUG
import Foundation
import Testing
@testable import CBTipul

struct GoogleCalendarDebugTests {
    @Test func decodesAuthorizationAndStatus() throws {
        let data = Data(#"{"authorization_url":"https://accounts.google.com/o/oauth2/v2/auth?state=synthetic"}"#.utf8)
        #expect(try GoogleCalendarDebugResponse.authorizationURL(data).host == "accounts.google.com")
        #expect(try GoogleCalendarDebugResponse.authorized(Data(#"{"authorized":true}"#.utf8)))
        #expect(try !GoogleCalendarDebugResponse.authorized(Data(#"{"authorized":false}"#.utf8)))
    }
    @Test func diagnosticsNeverRenderRawBodiesOrURLs() {
        #expect(GoogleCalendarDebugResponse.errorCode(Data(#"{"error":"access_denied"}"#.utf8)) == "access_denied")
        #expect(GoogleCalendarDebugResponse.errorCode(Data(#"{"error":{"code":"provider_unavailable"}}"#.utf8)) == "provider_unavailable")
        #expect(GoogleCalendarDebugResponse.errorCode(Data(#"{"error":"https://example.com/?token=secret"}"#.utf8)) == nil)
        #expect(GoogleCalendarDebugResponse.errorCode(Data(#"{"message":"sensitive body","access_token":"synthetic"}"#.utf8)) == nil)
    }
    @Test func rejectsInvalidAuthorizationURL() {
        #expect(throws: (any Error).self) {
            try GoogleCalendarDebugResponse.authorizationURL(Data(#"{"authorization_url":"file:///tmp/test"}"#.utf8))
        }
    }
}
#endif

@MainActor struct GoogleCalendarSyncTests {
    private func payload(enabled: Bool = false, ready: Bool = false, issue: String? = nil, stamp: String? = nil) -> Data {
        try! JSONSerialization.data(withJSONObject: ["authorized": true, "enabled": enabled, "calendar_ready": ready, "issue": issue as Any? ?? NSNull(), "last_synced_at": stamp as Any? ?? NSNull()])
    }
    @Test func enableIsServerBackedAndDoesNotClaimExport() async {
        let state = GoogleCalendarSyncState(); state.bind("synthetic-A")
        var actions: [String] = []
        await state.perform("enable") { endpoint, action in
            #expect(endpoint == "google-calendar-sync")
            actions.append(action)
            return payload(enabled: true)
        }
        #expect(actions == ["enable", "status"])
        #expect(state.status?.enabled == true)
        #expect(state.status?.message == L10n.calendarSetupPending)
        #expect(state.status?.last_synced_at == nil)
    }
    @Test func lostMutationRechecksBeforeRetry() async {
        let state = GoogleCalendarSyncState(); state.bind("synthetic-A")
        var actions: [String] = []
        await state.perform("pause") { _, action in
            actions.append(action)
            if action == "pause" { throw ClientFailure.service }
            return payload(enabled: false)
        }
        #expect(actions == ["pause", "status"])
        #expect(state.failed)
        #expect(state.status?.enabled == false)
        await state.perform { _, _ in throw ClientFailure.service }
        #expect(state.status == nil)
        #expect(state.failed)
        await state.perform { _, _ in payload(enabled: true, ready: true) }
        #expect(!state.failed)
        #expect(state.status?.message == L10n.calendarSyncPending)
    }
    @Test func accountSwitchDropsInFlightResultAndNoDuplicateTap() async {
        let state = GoogleCalendarSyncState(); state.bind("synthetic-A")
        var calls = 0
        await state.perform("enable") { _, _ in
            calls += 1
            await state.perform("enable") { _, _ in calls += 1; return payload() }
            state.bind("synthetic-B")
            return payload(enabled: true)
        }
        #expect(calls == 1)
        #expect(state.status == nil)
        #expect(!state.busy)
    }
    @Test func leavingDropsLateConnectionURL() async {
        let state = GoogleCalendarSyncState(); state.bind("synthetic-A")
        let url = await state.connect { endpoint, action in
            #expect(endpoint == "google-calendar-connect")
            #expect(action == "begin")
            state.invalidate()
            return Data(#"{"authorization_url":"https://accounts.google.com/synthetic"}"#.utf8)
        }
        #expect(url == nil)
    }
    @Test func reenablingWaitsForNewWorkerProgress() async {
        let state = GoogleCalendarSyncState(); state.bind("synthetic-A")
        let old = "2026-12-14T12:00:00Z"
        await state.perform { _, _ in payload(ready:true, stamp:old) }
        await state.perform("enable") { _, _ in payload(enabled:true,ready:true,stamp:old) }
        #expect(state.message == L10n.calendarSyncPending)
        await state.perform { _, _ in payload(enabled:true,ready:true,stamp:"2026-12-15T12:00:00Z") }
        #expect(state.message == L10n.calendarWorkerProgress)
    }
    @Test func allWorkerStatesAreDistinct() throws {
        for (issue, text) in [("retrying",L10n.calendarRetrying),("reconnect_required",L10n.calendarReconnect),("calendar_unavailable",L10n.calendarUnavailable),("calendar_setup_uncertain",L10n.calendarUncertain)] {
            let value = try JSONDecoder().decode(GoogleCalendarSyncStatus.self, from: payload(enabled:true, issue:issue))
            #expect(value.message == text)
        }
        let value = try JSONDecoder().decode(GoogleCalendarSyncStatus.self, from: payload(enabled:true,ready:true,stamp:"2026-12-15T12:00:00Z"))
        #expect(value.message == L10n.calendarWorkerProgress)
    }
}
