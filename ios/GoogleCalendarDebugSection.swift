import SwiftUI
import Supabase

nonisolated enum GoogleCalendarDebugResponse {
    static func authorizationURL(_ data: Data) throws -> URL {
        struct Begin: Decodable { let authorization_url: String }
        let value = try JSONDecoder().decode(Begin.self, from: data)
        guard let url = URL(string: value.authorization_url), url.scheme == "https",
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else {
            throw ClientFailure.service
        }
        return url
    }
    static func authorized(_ data: Data) throws -> Bool {
        struct Status: Decodable { let authorized: Bool }
        return try JSONDecoder().decode(Status.self, from: data).authorized
    }
    static func errorCode(_ data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let value = json["code"] as? String ?? (json["error"] as? [String: Any])?["code"] as? String ?? json["error"] as? String
        // Display only a short machine code, never arbitrary messages, URLs or bodies.
        guard let value, value.range(of: "^[a-zA-Z][a-zA-Z0-9_-]{0,63}$", options: .regularExpression) != nil else { return nil }
        return value
    }
}

nonisolated struct GoogleCalendarSyncStatus: Decodable, Equatable {
    let authorized: Bool
    let enabled: Bool
    let calendar_ready: Bool
    let issue: String?
    let last_synced_at: String?

    @MainActor var message: String {
        switch issue {
        case "retrying": return L10n.calendarRetrying
        case "reconnect_required": return L10n.calendarReconnect
        case "calendar_unavailable": return L10n.calendarUnavailable
        case "calendar_setup_uncertain": return L10n.calendarUncertain
        case .some: return L10n.calendarFailed
        case nil: break
        }
        if !authorized { return L10n.calendarNeedsConnection }
        if !enabled { return L10n.calendarPaused }
        if !calendar_ready { return L10n.calendarSetupPending }
        return last_synced_at == nil ? L10n.calendarSyncPending : L10n.calendarWorkerProgress
    }
}

@MainActor @Observable final class GoogleCalendarSyncState {
    typealias Request = @MainActor (String, String) async throws -> Data
    private(set) var status: GoogleCalendarSyncStatus?
    private(set) var busy = false
    private(set) var failed = false
    private(set) var owner: String?
    private var generation = UUID()
    private var waitingForWorker = false
    private var enableBaseline: String?
    var message: String? {
        guard let status else { return nil }
        if waitingForWorker && status.enabled && status.issue == nil {
            return status.calendar_ready ? L10n.calendarSyncPending : L10n.calendarSetupPending
        }
        return status.message
    }
    private func accept(_ data: Data) throws {
        let value = try JSONDecoder().decode(GoogleCalendarSyncStatus.self, from: data)
        status = value
        if !value.enabled || (value.last_synced_at != nil && value.last_synced_at != enableBaseline) {
            waitingForWorker = false
        }
    }

    func bind(_ id: String?) {
        guard owner != id else { return }
        owner = id; generation = UUID(); status = nil; busy = false; failed = false; waitingForWorker = false; enableBaseline = nil
    }
    func invalidate() { generation = UUID(); status = nil; busy = false; failed = false }
    func perform(_ action: String = "status", request: Request) async {
        guard owner != nil, !busy else { return }
        let epoch = generation
        if action == "enable" { enableBaseline = status?.last_synced_at; waitingForWorker = true }
        busy = true; failed = false
        defer { if generation == epoch { busy = false } }
        do {
            let data = try await request("google-calendar-sync", action)
            guard epoch == generation else { return }
            try accept(data)
        } catch {
            guard epoch == generation else { return }
            failed = true; status = nil
        }
        // Reconcile uncertain mutations rather than treating an enable/pause response as export proof.
        if action != "status" {
            do {
                let data = try await request("google-calendar-sync", "status")
                guard epoch == generation else { return }
                try accept(data)
            } catch {
                guard epoch == generation else { return }
                failed = true; status = nil
            }
        }
    }
    func connect(request: Request) async -> URL? {
        guard owner != nil, !busy else { return nil }
        let epoch = generation
        busy = true; failed = false
        defer { if epoch == generation { busy = false } }
        do {
            let data = try await request("google-calendar-connect", "begin")
            guard epoch == generation else { return nil }
            return try GoogleCalendarDebugResponse.authorizationURL(data)
        } catch {
            if epoch == generation { failed = true }
            return nil
        }
    }
    func browserFailed() { failed = true }
}

struct GoogleCalendarSyncSection: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = GoogleCalendarSyncState()
    @State private var confirming = false

    var body: some View {
        Section {
            Toggle(L10n.calendarSyncTitle, isOn: Binding(
                get: { model.status?.enabled ?? false },
                set: { enabled in
                    if enabled { confirming = true }
                    else { perform("pause") }
                }))
                .disabled(model.busy || model.status == nil || (model.status?.authorized == false && model.status?.enabled != true))
                .accessibilityIdentifier("googleCalendar.sync.toggle")
            if let status = model.status {
                Text(model.message ?? status.message).font(.subheadline).foregroundStyle(Theme.textBody)
                    .accessibilityIdentifier("googleCalendar.sync.status")
                if let stamp = status.last_synced_at,
                   let date = ISO8601DateFormatter().date(from: stamp) ?? fractionalDate(stamp) {
                    Text(L10n.calendarLastSync + " " + date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(Theme.textBody)
                }
                if !status.authorized || status.issue == "reconnect_required" {
                    Button(L10n.googleCalendarConnect) { connect() }.disabled(model.busy)
                }
            }
            if model.busy { ProgressView().accessibilityLabel(L10n.calendarLoading) }
            if model.failed {
                Text(L10n.calendarFailed).foregroundStyle(Theme.error)
            }
            Button(model.failed ? L10n.retry : L10n.googleCalendarCheck) { perform("status") }
                .disabled(model.busy)
        } header: { Text(L10n.calendarTitle) }
          footer: { Text(L10n.calendarPauseExplanation) }
        .alert(L10n.calendarSyncTitle, isPresented: $confirming) {
            Button(L10n.calendarEnable) { perform("enable") }
            Button(L10n.cancel, role: .cancel) { }
        } message: { Text(L10n.calendarEnableExplanation) }
        .task(id: auth.currentUserId) {
            confirming = false
            model.bind(auth.isTherapistAuthenticated ? auth.currentUserId : nil)
            await model.perform(request: request)
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { perform("status") } }
        .onDisappear { confirming = false; model.invalidate() }
    }
    private func fractionalDate(_ stamp: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: stamp)
    }
    private func request(_ endpoint: String, _ action: String) async throws -> Data {
        guard auth.isTherapistAuthenticated, let owner = model.owner, owner == auth.currentUserId else { throw CancellationError() }
        let data: Data = try await auth.client.functions.invoke(endpoint,
            options: .init(method: .post, body: ["action": action]), decode: { data, _ in data })
        guard auth.currentUserId == owner, auth.isTherapistAuthenticated else { throw CancellationError() }
        return data
    }
    private func perform(_ action: String) {
        Task { await model.perform(action, request: request) }
    }
    private func connect() {
        Task {
            if let url = await model.connect(request: request), model.owner == auth.currentUserId {
                let owner = model.owner
                openURL(url) { opened in
                    if !opened, owner == auth.currentUserId { model.browserFailed() }
                }
            }
        }
    }
}
