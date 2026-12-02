import SwiftUI
import OSLog
import Supabase

/// Errors from saving patients, sessions, and questionnaires.
enum PatientStoreError: LocalizedError {
    case patientNotSaved
    case sessionNotSaved
    case updateRejected

    var errorDescription: String? {
        switch self {
        case .patientNotSaved:
            return L10n.patientNotSavedError
        case .sessionNotSaved:
            return L10n.sessionNotSavedError
        case .updateRejected:
            return L10n.updateRejectedError
        }
    }
}

/// The `id` column of a freshly inserted row.
private nonisolated struct InsertedRow: Decodable {
    let id: DatabaseID
}

/// Row shape for inserts into the `Patients` table. The name is deliberately
/// not sent: it lives only in the local identity store.
private nonisolated struct NewPatientRecord: Encodable {
    let active: Bool
}

/// Row shape for inserts into the `Sessions` table.
private nonisolated struct NewSessionRecord: Encodable {
    let patientID: DatabaseID
    let sessionDate: String
    let notes: String?
    let sessionType: SessionType?
    let structuredNotes: WhisperService.CBTSessionAnalysis?

    enum CodingKeys: String, CodingKey {
        case patientID = "patient_id"
        case sessionDate = "session_date"
        case notes
        case sessionType = "type"
        case structuredNotes = "structured_notes"
    }
}

/// Row shape for inserts into the combined questionnaire table.
private nonisolated struct NewQuestionnaireRecord: Encodable {
    let patientID: DatabaseID
    let sessionID: DatabaseID?
    let answeredDate: String
    let gad7Answers: [Int]
    let phq9Answers: [Int]
    let interferenceLevel: Int?
    let combinedNotes: QuestionnaireNotes

    enum CodingKeys: String, CodingKey {
        case patientID = "patient_id"
        case sessionID = "session_id"
        case answeredDate = "answered_date"
        case gad7Answers = "gad7_answers"
        case phq9Answers = "phq9_answers"
        case interferenceLevel = "interference_level"
        case combinedNotes = "combined_notes"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(patientID, forKey: .patientID)
        if let sessionID {
            try container.encode(sessionID, forKey: .sessionID)
        } else {
            try container.encodeNil(forKey: .sessionID)
        }
        try container.encode(answeredDate, forKey: .answeredDate)
        try container.encode(gad7Answers, forKey: .gad7Answers)
        try container.encode(phq9Answers, forKey: .phq9Answers)
        try container.encodeIfPresent(interferenceLevel, forKey: .interferenceLevel)
        try container.encode(combinedNotes, forKey: .combinedNotes)
    }
}

/// Row shape for updates of an existing CombinedMood questionnaire by `id`.
private nonisolated struct UpdatedQuestionnaireRecord: Encodable {
    let sessionID: DatabaseID?
    let answeredDate: String
    let gad7Answers: [Int]
    let phq9Answers: [Int]
    let interferenceLevel: Int?
    let combinedNotes: QuestionnaireNotes

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
        case answeredDate = "answered_date"
        case gad7Answers = "gad7_answers"
        case phq9Answers = "phq9_answers"
        case interferenceLevel = "interference_level"
        case combinedNotes = "combined_notes"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let sessionID {
            try container.encode(sessionID, forKey: .sessionID)
        } else {
            try container.encodeNil(forKey: .sessionID)
        }
        try container.encode(answeredDate, forKey: .answeredDate)
        try container.encode(gad7Answers, forKey: .gad7Answers)
        try container.encode(phq9Answers, forKey: .phq9Answers)
        try container.encodeIfPresent(interferenceLevel, forKey: .interferenceLevel)
        try container.encode(combinedNotes, forKey: .combinedNotes)
    }
}

/// Row shape for selects from the `Patients` table. Names are deliberately
/// not selected: they come from the local identity store, and are being
/// removed from the backend entirely.
private nonisolated struct PatientRow: Decodable {
    let id: DatabaseID
    let active: Bool?
    let notes: String?
    let patientFormulation: PatientFormulation?

    enum CodingKeys: String, CodingKey {
        case id
        case active
        case notes
        case patientFormulation = "formulation"
    }
}

/// Row shape for updates of a patient's formulation.
private nonisolated struct UpdatedPatientFormulationRecord: Encodable {
    let patientFormulation: PatientFormulation

    enum CodingKeys: String, CodingKey {
        case patientFormulation = "formulation"
    }
}

/// Row shape for selects from the `Sessions` table.
private nonisolated struct SessionRow: Decodable {
    let id: DatabaseID
    let patientID: DatabaseID
    let sessionDate: String
    let notes: String?
    let sessionType: SessionType?
    let structuredNotes: WhisperService.CBTSessionAnalysis?

    enum CodingKeys: String, CodingKey {
        case id
        case patientID = "patient_id"
        case sessionDate = "session_date"
        case notes
        case sessionType = "type"
        case structuredNotes = "structured_notes"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(DatabaseID.self, forKey: .id)
        patientID = try container.decode(DatabaseID.self, forKey: .patientID)
        sessionDate = try container.decode(String.self, forKey: .sessionDate)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        sessionType = try container.decodeIfPresent(SessionType.self, forKey: .sessionType)
        // Fail-soft: analyses saved under the old schema don't decode and
        // are deliberately dropped instead of failing the whole fetch.
        structuredNotes = (try? container.decodeIfPresent(
            WhisperService.CBTSessionAnalysis.self, forKey: .structuredNotes)) ?? nil
        if structuredNotes == nil, container.contains(.structuredNotes) {
            let sessionID = id.queryValue
            AppLog.store.warning("Dropped undecodable structured notes on session \(sessionID, privacy: .public) (old schema)")
        }
    }
}

/// Row shape for updates of a patient's notes and active flag.
private nonisolated struct UpdatedPatientNotesRecord: Encodable {
    let notes: String?
    let active: Bool
}

/// Row shape for an immediate active-flag update.
private nonisolated struct UpdatedPatientStatusRecord: Encodable {
    let active: Bool
}

/// Row shape for updates of an existing `Sessions` row.
nonisolated struct UpdatedSessionRecord: Encodable {
    let sessionDate: String
    let notes: String?
    let sessionType: SessionType?
    let structuredNotes: WhisperService.CBTSessionAnalysis?

    enum CodingKeys: String, CodingKey {
        case sessionDate = "session_date"
        case notes
        case sessionType = "type"
        case structuredNotes = "structured_notes"
    }

    // Encode notes and type explicitly so clearing them writes NULL instead of
    // leaving the column untouched (synthesized encoding skips nil keys).
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(sessionDate, forKey: .sessionDate)
        try container.encode(notes, forKey: .notes)
        try container.encode(sessionType, forKey: .sessionType)
        try container.encodeIfPresent(structuredNotes, forKey: .structuredNotes)
    }
}

/// Row shape for selects from the combined questionnaire table.
private nonisolated struct QuestionnaireRow: Decodable {
    let createdBy: String?
    let id: DatabaseID
    let sessionID: DatabaseID?
    let answeredDate: String?
    let gad7Answers: [Int]?
    let phq9Answers: [Int]?
    let interferenceLevel: Int?
    let combinedNotes: QuestionnaireNotes?

    enum CodingKeys: String, CodingKey {
        case createdBy = "created_by"
        case id
        case sessionID = "session_id"
        case answeredDate = "answered_date"
        case gad7Answers = "gad7_answers"
        case phq9Answers = "phq9_answers"
        case interferenceLevel = "interference_level"
        case combinedNotes = "combined_notes"
    }
}

/// Disk-cache snapshot of a session.
private nonisolated struct CachedSession: Codable {
    var loadedClinicalRecord: ClinicalLoadedRecord? = nil
    let databaseID: DatabaseID?
    let date: Date
    let notes: String
    /// Optional so cache files written before session types existed decode.
    let type: SessionType?
    /// Optional so cache files written before structured notes existed decode.
    let structuredNotes: WhisperService.CBTSessionAnalysis?

    init(databaseID: DatabaseID?, date: Date, notes: String,
         type: SessionType?, structuredNotes: WhisperService.CBTSessionAnalysis?, loadedClinicalRecord: ClinicalLoadedRecord? = nil) {
        self.loadedClinicalRecord = loadedClinicalRecord
        self.databaseID = databaseID
        self.date = date
        self.notes = notes
        self.type = type
        self.structuredNotes = structuredNotes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        loadedClinicalRecord = try container.decodeIfPresent(ClinicalLoadedRecord.self, forKey: .loadedClinicalRecord)
        databaseID = try container.decodeIfPresent(DatabaseID.self, forKey: .databaseID)
        date = try container.decode(Date.self, forKey: .date)
        notes = try container.decode(String.self, forKey: .notes)
        type = try container.decodeIfPresent(SessionType.self, forKey: .type)
        // Fail-soft: analyses cached under the old schema don't decode and
        // are deliberately dropped instead of failing the whole cache.
        structuredNotes = (try? container.decodeIfPresent(
            WhisperService.CBTSessionAnalysis.self, forKey: .structuredNotes)) ?? nil
        if structuredNotes == nil, container.contains(.structuredNotes) {
            AppLog.store.warning("Dropped undecodable cached structured notes (old schema)")
        }
    }
}

/// Disk-cache snapshot of a patient.
private nonisolated struct CachedPatient: Codable {
    var loadedClinicalRecord: ClinicalLoadedRecord? = nil
    let databaseID: DatabaseID?
    var firstName: String
    var lastName: String
    let active: Bool
    /// Optional so cache files written before notes existed still decode.
    let notes: String?
    let sessions: [CachedSession]
    /// The therapist's formulation lives only in this cache, never in the
    /// database. Optional so older cache files still decode.
    let formulation: PatientFormulation?
}

/// Store of the therapist's patients, backed by the Supabase `Patients` table.
///
/// Patients and their sessions are loaded from the database when the patient
/// list appears; adding a patient, session, or questionnaire inserts a row.
@Observable
@MainActor
final class PatientStore {
    private let client: SupabaseClient

    /// Gate every patient-related free text must pass before an upload:
    /// unchanged text loaded from Supabase goes through untouched, anything
    /// new or edited is anonymized first. Kept here — the app's single
    /// Supabase write path — so no screen can bypass it.
    private let textGate: ClinicalTextGate

    var patients: [Patient] = []
    private(set) var discoveryPatientsLoaded = false

    /// Local patientID → name store, populated whenever the patient list
    /// loads (Phase 1 of moving patient names off the backend).
    private var nameCreationRecovery: (owner: String?, creationID: UUID, patient: Patient)?
    private let identityStore = PatientIdentityStore()
    let nameSync: PatientNameSync

    /// Cache of each patient's saved questionnaires (newest first), keyed by
    /// the patient's database ID. Filled by `loadQuestionnaires` and kept in
    /// sync by `saveQuestionnaire`.
    private(set) var questionnairesByPatient: [DatabaseID: [CompletedQuestionnaire]] = [:]

    /// When true, the in-memory clinic is the local demo sample — no
    /// Supabase writes, and network reloads are skipped.
    private(set) var isDemoMode = false
    /// Whether the bundled sample records have been installed in this demo clinic.
    private(set) var showcaseDataLoaded = false

    /// `anonymizeText` overrides the anonymization call, for tests only;
    /// the app always uses `ClinicalTextAnonymizer` on the shared client.
    private let persistPatientCache: Bool
    private let patientCacheURL: URL

    init(client: SupabaseClient,
         persistPatientCache: Bool = true,
         patientCacheURL: URL? = nil,
         anonymizeText: (@Sendable (String) async throws -> String)? = nil) {
        self.client = client
        self.nameSync = PatientNameSync(client: client)
        self.persistPatientCache = persistPatientCache
        self.patientCacheURL = patientCacheURL ?? Self.patientsCacheURL
        let anonymizer = ClinicalTextAnonymizer(client: client)
        textGate = ClinicalTextGate(
            anonymize: anonymizeText ?? { try await anonymizer.anonymize($0) }
        )
        nameSync.changed = { [weak self] in self?.applySynchronizedNames() }
        nameSync.removeLegacy = { [weak self] id, expected in
            guard let self else { throw NameSyncFailure(code: "local_storage") }
            // Cache first: a failure must not delete the Keychain source.
            if self.persistPatientCache, FileManager.default.fileExists(atPath: self.patientCacheURL.path) {
                let data = try Data(contentsOf: self.patientCacheURL)
                var rows = try JSONDecoder().decode([CachedPatient].self, from: data)
                for i in rows.indices where rows[i].databaseID?.queryValue.lowercased() == id {
                    rows[i].firstName = ""; rows[i].lastName = ""
                }
                try JSONEncoder().encode(rows).write(to: self.patientCacheURL, options: [.atomic, .completeFileProtection])
            }
            try self.identityStore.removeMigratedName(patientID: .text(id), expected: expected)
            // Preserve localName and PatientNameResolver (the current server-name cache).
            if let patient = self.patients.first(where: { $0.id.queryValue.lowercased() == id }) {
                patient.firstName = ""; patient.lastName = ""
            }
        }
        nameSync.readLegacy = { [weak self] id in
            guard let self else { return nil }
            if let name = try self.identityStore.legacyName(for: .text(id)) { return name }
            if let patient = self.patients.first(where: { $0.id.queryValue.lowercased() == id.lowercased() }), !patient.backendName.isEmpty { return patient.backendName }
            // Reading a legacy mapping must never publish a preliminary list.
            let cached: [CachedPatient]
            if self.persistPatientCache, FileManager.default.fileExists(atPath: self.patientCacheURL.path) {
                cached = try JSONDecoder().decode([CachedPatient].self, from: Data(contentsOf: self.patientCacheURL))
            } else { cached = [] }
            guard let row = cached.first(where: { $0.databaseID?.queryValue.lowercased() == id.lowercased() }) else { return nil }
            let name = [row.firstName, row.lastName].filter { !$0.isEmpty }.joined(separator: " ")
            return name.isEmpty ? nil : name
        }
    }

    private func applySynchronizedNames() {
        if nameCreationRecovery?.owner != nameSync.account { nameCreationRecovery = nil }
        guard !isDemoMode else { return }
        for patient in patients {
            patient.localName = nameSync.displayed(patient.id.queryValue, legacy: nil)
            if nameSync.migrationComplete && nameSync.hasConfirmed(patient.id.queryValue) { patient.firstName = ""; patient.lastName = "" }
            if let name = patient.localName { PatientNameResolver.setDisplayName(name, forPatientId: patient.id.queryValue) }
        }
        if !patients.isEmpty { saveCachedPatients() }
    }

    private func scheduleNameSync() {
        guard !isDemoMode else { return }
        nameSync.register(Dictionary(uniqueKeysWithValues: patients.map { ($0.id.queryValue, Optional<String>.none) }))
        applySynchronizedNames()
        Task { await nameSync.refresh(force: true) }
    }

    func clearSummaryProcessingCache() { textGate.resetForAccountChange() }

    var resetDemoContent: () -> Void = {}

    private func clearDemoContent() {
        DemoClinicStore.clearAll()
        DeviceDraftStorage.resetDemo()
        resetDemoContent()
    }

    /// Opens a fresh, separate local sample clinic.
    func enterDemoMode() {
        guard !isDemoMode else { return }
        EntitlementState.shared.setLocalDemo(true)
        isDemoMode = true
        TelemetryClient.shared.setDemo(true)
        AIDataSharingConsentStore.shared.setDemoBypass(true)
        showcaseDataLoaded = false
        patients = []
        discoveryPatientsLoaded = false
        questionnairesByPatient = [:]

        clearDemoContent()
        loadShowcaseDemoData()
    }

    /// Installs bundled patients once, including migration from old tutorial clinics.
    func loadShowcaseDemoData() {
        guard isDemoMode, !showcaseDataLoaded else { return }
        let bundle = DemoData.makeBundle()
        let existingIDs = Set(patients.map(\.id))

        for patient in bundle.patients where DemoData.isShowcaseID(patient.id) {
            guard !existingIDs.contains(patient.id) else { continue }
            if let name = patient.localName, !name.isEmpty {
                DemoClinicStore.saveName(name, for: patient.id)
            } else if !patient.backendName.isEmpty {
                DemoClinicStore.saveName(patient.backendName, for: patient.id)
                patient.localName = patient.backendName
            }
            markFormulationSafe(patient.formulation)
            for session in patient.sessions {
                textGate.markSafe(session.notes)
                markAnalysisSafe(session.structuredNotes)
            }
            patients.append(patient)
        }

        for (patientID, records) in bundle.questionnairesByPatient
            where DemoData.isShowcaseID(patientID) {
            questionnairesByPatient[patientID] = records
        }
        for (patientID, response) in bundle.preparationsByPatient
            where DemoData.isShowcaseID(patientID) {
            _ = SavedPreparation.save(response, for: patientID)
        }

        for patient in patients where questionnairesByPatient[patient.id] == nil {
            questionnairesByPatient[patient.id] = []
        }

        showcaseDataLoaded = true
        persistDemoClinic()
        AppLog.store.notice("Loaded showcase demo patients")
    }

    /// Discards the sample clinic, then reloads the real clinic.
    func exitDemoMode() async {
        guard isDemoMode else { return }
        clearDemoContent()
        EntitlementState.shared.setLocalDemo(false)
        isDemoMode = false
        TelemetryClient.shared.setDemo(false)
        AIDataSharingConsentStore.shared.setDemoBypass(false)
        showcaseDataLoaded = false
        patients = []
        discoveryPatientsLoaded = false
        questionnairesByPatient = [:]
        do {
            try await loadPatients()
        } catch {
            AppLog.store.error("Reload after demo exit failed: \(error.localizedDescription, privacy: .public)")
        }
        AppLog.store.notice("Exited demo mode; discarded sample clinic")
    }

    /// Removes therapist-created tutorial patients so the checklist can run again.
    func restartDemoTutorial() {
        guard isDemoMode else { return }
        let demoIDs = patients.filter { DemoData.isDemoID($0.id) }.map(\.id)
        patients.removeAll { DemoData.isDemoID($0.id) }
        for id in demoIDs {
            questionnairesByPatient[id] = nil
            DemoClinicStore.deleteName(for: id)
            DemoClinicStore.deletePreparation(for: id)
        }
        showcaseDataLoaded = false
        persistDemoClinic()
        AppLog.store.notice("Restarted demo tutorial; removed \(demoIDs.count) demo patients")
    }

    /// Writes the in-memory demo clinic to the demo-only stores.
    private func persistDemoClinic() {
        guard isDemoMode else { return }
        let snapshot = DemoClinicStore.Snapshot(
            patients: patients.map { patient in
                DemoClinicStore.PatientRecord(
                    id: patient.id,
                    firstName: patient.firstName,
                    lastName: patient.lastName,
                    active: patient.status == .active,
                    notes: patient.notes,
                    sessions: patient.sessions.map {
                        DemoClinicStore.SessionRecord(
                            databaseID: $0.databaseID,
                            date: $0.date,
                            notes: $0.notes,
                            type: $0.type,
                            structuredNotes: $0.structuredNotes
                        )
                    },
                    formulation: patient.formulation
                )
            },
            questionnairesByPatient: Dictionary(
                uniqueKeysWithValues: questionnairesByPatient.map {
                    ($0.key.queryValue, $0.value)
                }
            ),
            includesSampleData: showcaseDataLoaded
        )
        DemoClinicStore.saveClinic(snapshot)
        var names = DemoClinicStore.loadNames()
        for patient in patients {
            if let name = patient.localName, !name.isEmpty {
                names[patient.id.queryValue] = name
            }
        }
        DemoClinicStore.saveNames(names)
        // Nested patient/session edits don't change array identity; reassign
        // so checklist observers refresh after demo mutations.
        patients = patients
    }

    private func applyDemoSnapshot(_ snapshot: DemoClinicStore.Snapshot) {
        let names = DemoClinicStore.loadNames()
        let demoRecords = snapshot.patients.filter {
            DemoData.isDemoID($0.id)
        }
        patients = demoRecords.map { record in
            let patient = Patient(
                id: record.id,
                firstName: record.firstName,
                lastName: record.lastName,
                status: record.active ? .active : .inactive,
                notes: record.notes,
                sessions: record.sessions.map {
                    Session(
                        databaseID: $0.databaseID,
                        date: $0.date,
                        notes: $0.notes,
                        type: $0.type,
                        structuredNotes: $0.structuredNotes
                    )
                }
            )
            patient.formulation = record.formulation
            patient.localName = names[record.id.queryValue]
            markFormulationSafe(patient.formulation)
            textGate.markSafe(patient.notes)
            for session in patient.sessions {
                textGate.markSafe(session.notes)
                markAnalysisSafe(session.structuredNotes)
            }
            return patient
        }
        questionnairesByPatient = Dictionary(
            uniqueKeysWithValues: snapshot.questionnairesByPatient.compactMap { key, value in
                let id = DatabaseID.text(key)
                guard DemoData.isDemoID(id) else { return nil }
                return (id, value)
            }
        )
        for patient in patients where questionnairesByPatient[patient.id] == nil {
            questionnairesByPatient[patient.id] = []
        }
    }

    // MARK: - Anonymization gate helpers

    /// Marks a formulation's free-text fields as already safely stored.
    private func markFormulationSafe(_ formulation: PatientFormulation?) {
        guard let formulation else { return }
        textGate.markSafe(formulation.treatmentGoal)
        textGate.markSafe(formulation.coreBelief)
        formulation.keyAutomaticThoughts.forEach { textGate.markSafe($0) }
        formulation.maintainingBehaviors.forEach { textGate.markSafe($0) }
        textGate.markSafe(formulation.therapistHypothesis)
        if let cycle = formulation.keyCBTCycle {
            markCycleSafe(cycle)
        }
    }

    private func markCycleSafe(_ cycle: CBTCycle) {
        textGate.markSafe(cycle.triggerSituation)
        textGate.markSafe(cycle.automaticThought)
        textGate.markSafe(cycle.emotion)
        textGate.markSafe(cycle.behavior)
        textGate.markSafe(cycle.shortTermConsequence)
        textGate.markSafe(cycle.longTermConsequence)
        textGate.markSafe(cycle.evidence)
    }

    /// Marks an AI analysis' text fields as safe to persist. Called for
    /// analyses loaded back from the database and — via
    /// `registerAIAnalysis` — for fresh Edge Function output, so only the
    /// therapist's own edits to a summary go through anonymization.
    private func markAnalysisSafe(_ analysis: WhisperService.CBTSessionAnalysis?) {
        guard let analysis else { return }
        textGate.markSafe(analysis.sessionSummary)
        for situation in analysis.keySituations {
            textGate.markSafe(situation.situation)
            textGate.markSafe(situation.whyItMatters)
        }
        for nat in analysis.possibleNats {
            textGate.markSafe(nat.thought)
            textGate.markSafe(nat.situation)
            textGate.markSafe(nat.emotion)
            textGate.markSafe(nat.behavior)
        }
        for question in analysis.followUpQuestions {
            textGate.markSafe(question.question)
            textGate.markSafe(question.reason)
        }
    }

    /// Anonymizes text on behalf of a view flow (e.g. a fresh voice
    /// transcription) through the same gate every save uses, so the result
    /// can be shown in a field and saved afterwards without a second call.
    /// Only restored from the authenticated account's protected recovery receipt.
    func registerRecoveredAnonymizedSummary(original: String, anonymized: String) {
        // A recovery value identical to its source may be an encrypted-storage draft.
        // Never promote it to an AI-safe value merely because it was persisted locally.
        if original != anonymized { textGate.restorePrepared(original: original, anonymized: anonymized) }
    }

    func summaryRequiresAnonymization(_ text: String) -> Bool { textGate.requiresProcessing(text) }

    func anonymizedText(_ text: String) async throws -> String {
        try await textGate.prepare(text) ?? ""
    }

    /// Registers a fresh AI-generated session analysis so its unedited text
    /// is not sent back through the anonymizer when it is saved. The
    /// analysis was produced server-side, not entered by the user; any field
    /// the therapist later edits leaves this set and is anonymized on save.
    func registerAIAnalysis(_ analysis: WhisperService.CBTSessionAnalysis) {
        markAnalysisSafe(analysis)
    }

    /// A copy of the formulation in which every free-text field is safe to
    /// upload. Throws before anything was sent if any field fails.
    private func anonymized(_ formulation: PatientFormulation) async throws -> PatientFormulation {
        var result = formulation
        result.treatmentGoal = try await textGate.prepare(formulation.treatmentGoal ?? "")
        result.coreBelief = try await textGate.prepare(formulation.coreBelief ?? "")
        result.keyAutomaticThoughts = try await textGate.prepare(notes: formulation.keyAutomaticThoughts)
        result.maintainingBehaviors = try await textGate.prepare(notes: formulation.maintainingBehaviors)
        result.therapistHypothesis = try await textGate.prepare(formulation.therapistHypothesis ?? "")
        if let cycle = formulation.keyCBTCycle {
            // `evidence` is immutable, so the anonymized copy is rebuilt.
            result.keyCBTCycle = CBTCycle(
                triggerSituation: try await textGate.prepare(cycle.triggerSituation ?? ""),
                automaticThought: try await textGate.prepare(cycle.automaticThought ?? ""),
                emotion: try await textGate.prepare(cycle.emotion ?? ""),
                behavior: try await textGate.prepare(cycle.behavior ?? ""),
                shortTermConsequence: try await textGate.prepare(cycle.shortTermConsequence ?? ""),
                longTermConsequence: try await textGate.prepare(cycle.longTermConsequence ?? ""),
                evidence: try await textGate.prepare(cycle.evidence) ?? "",
                confidence: cycle.confidence
            )
        }
        return result
    }

    /// A copy of the analysis in which every therapist-editable text field
    /// is safe to upload. Fields still holding the untouched AI output are
    /// registered as safe and skip the Edge Function.
    private func anonymized(
        _ analysis: WhisperService.CBTSessionAnalysis?
    ) async throws -> WhisperService.CBTSessionAnalysis? {
        guard var result = analysis else { return nil }
        result.sessionSummary = try await textGate.prepare(result.sessionSummary) ?? ""
        for index in result.keySituations.indices {
            result.keySituations[index].situation =
                try await textGate.prepare(result.keySituations[index].situation) ?? ""
            result.keySituations[index].whyItMatters =
                try await textGate.prepare(result.keySituations[index].whyItMatters) ?? ""
        }
        for index in result.possibleNats.indices {
            result.possibleNats[index].thought =
                try await textGate.prepare(result.possibleNats[index].thought) ?? ""
            result.possibleNats[index].situation =
                try await textGate.prepare(result.possibleNats[index].situation) ?? ""
            result.possibleNats[index].emotion =
                try await textGate.prepare(result.possibleNats[index].emotion ?? "")
            result.possibleNats[index].behavior =
                try await textGate.prepare(result.possibleNats[index].behavior ?? "")
        }
        for index in result.followUpQuestions.indices {
            result.followUpQuestions[index].question =
                try await textGate.prepare(result.followUpQuestions[index].question) ?? ""
            result.followUpQuestions[index].reason =
                try await textGate.prepare(result.followUpQuestions[index].reason) ?? ""
        }
        return result
    }

    /// The cached questionnaires of a patient, if they were loaded before.
    func cachedQuestionnaires(for patient: Patient) -> [CompletedQuestionnaire]? {
        questionnairesByPatient[patient.id]
    }

    #if DEBUG
    /// Give the offline notification fixture a server-shaped ID so it opens the result directly.
    func prepareUITestingQuestionnaireNotification(for patient: Patient) -> DatabaseID? {
        guard AuthManager.isUITesting, isDemoMode,
              ProcessInfo.processInfo.arguments.contains("-UITestingNotifications"),
              var records = questionnairesByPatient[patient.id], let first = records.first else { return nil }
        let id = DatabaseID.integer(900_000_001)
        records[0] = CompletedQuestionnaire(databaseID: id, sessionID: first.sessionID,
                                           answeredDate: first.answeredDate, questionnaire: first.questionnaire)
        questionnairesByPatient[patient.id] = records
        return id
    }
    #endif

    /// Replaces the in-memory patient list with the contents of the
    /// `Patients` and `Sessions` tables.
    /// Storage preserves original text. AI callers must use anonymizedText separately.
    func prepareSummaryForStorage(_ text: String, patientNotes: Bool = false) async throws -> String { text }
    private func clinicalJSON<T: Encodable>(_ value: T) throws -> AnyJSON {
        try JSONDecoder().decode(AnyJSON.self, from: JSONEncoder().encode(value))
    }
    private func saveEncrypted(_ endpoint: String, previous: ClinicalLoadedRecord?, id: DatabaseID? = nil,
                               changes: [String: AnyJSON]) async throws -> ClinicalLoadedRecord {
        if let id, previous?.id.lowercased() != id.queryValue.lowercased() { throw ClientFailure.conflict }
        let owner = client.auth.currentUser?.id, epoch = clinicalLoadEpoch
        guard owner != nil else { throw ClientFailure.expiredLogin }
        return try await ClinicalRecordSave.save(endpoint: endpoint, previous: previous, proposed: changes,
            checkpoint: { [self] in
                guard owner == client.auth.currentUser?.id, epoch == clinicalLoadEpoch, !isDemoMode else { throw CancellationError() }
            }, invoke: { [self] name, body in
                try await client.functions.invoke(name, options: FunctionInvokeOptions(body: body))
            })
    }
    private func applyEncryptedPatient(_ record: ClinicalLoadedRecord, to patient: Patient) throws {
        let row = try record.decode(PatientRow.self)
        patient.notes = row.notes ?? ""
        patient.formulation = row.patientFormulation
        patient.status = row.active == false ? .inactive : .active
        patient.loadedClinicalRecord = record
        saveCachedPatients()
    }
    private func saveEncryptedSession(_ session: Session, patient: Patient? = nil, beforeSave: (() throws -> Void)?) async throws {
        if patient != nil && session.type == nil { throw ClientFailure.validation }
        var changes: [String: AnyJSON] = ["session_date": .string(Self.dateOnlyFormatter.string(from: session.date)),
            "notes": .string(session.notes), "type": try clinicalJSON(session.type)]
        // Only a changed analysis replaces the server analysis; supplying changed notes
        // alone lets the server invalidate stale analysis atomically.
        let baseline = try session.loadedClinicalRecord?.decode(SessionRow.self)
        if let baseline {
            if session.notes == (baseline.notes ?? "") { changes.removeValue(forKey: "notes") }
            if session.type == baseline.sessionType { changes.removeValue(forKey: "type") }
            if Self.dateOnlyFormatter.string(from: session.date) == Self.dateOnlyFormatter.string(from: parseDate(baseline.sessionDate)) { changes.removeValue(forKey: "session_date") }
        }
        if session.structuredNotes != baseline?.structuredNotes { changes["structured_notes"] = try clinicalJSON(session.structuredNotes) }
        if let patient { changes["patient_id"] = .string(patient.id.queryValue.lowercased()) }
        try beforeSave?()
        let record = try await saveEncrypted("save-session", previous: session.loadedClinicalRecord, id: patient == nil ? session.databaseID : nil, changes: changes)
        let row = try record.decode(SessionRow.self)
        session.databaseID = row.id; session.date = parseDate(row.sessionDate)
        session.notes = row.notes ?? ""; session.type = row.sessionType; session.structuredNotes = row.structuredNotes
        session.loadedClinicalRecord = record
        if let patient { patient.sessions.append(session) } else { publishSavedSession(session) }
        saveCachedPatients()
    }

    private var clinicalLoadEpoch = UUID()
    private func loadClinical(_ endpoint: String, patient: String? = nil) async throws -> [ClinicalLoadedRecord] {
        let owner = client.auth.currentUser?.id, epoch = clinicalLoadEpoch
        guard owner != nil else { throw CancellationError() }
        return try await ClinicalRecordLoad.pages(endpoint: endpoint,
            parameters: patient.map { ["patient_id": .string($0.lowercased())] } ?? [:],
            checkpoint: { [self] in
                guard owner == client.auth.currentUser?.id, epoch == clinicalLoadEpoch, !isDemoMode else { throw CancellationError() }
            }, invoke: { [self] endpoint, body in
                #if DEBUG
                print("PatientLaunchTrace request=\(endpoint) t=\(ProcessInfo.processInfo.systemUptime)")
                #endif
                let page: [String: AnyJSON] = try await client.functions.invoke(endpoint, options: FunctionInvokeOptions(body: body))
                #if DEBUG
                if endpoint == "load-patients", case .array(let values) = page["records"] {
                    let rows = values.compactMap { value -> [String: AnyJSON]? in if case .object(let row) = value { return row }; return nil }
                    let strings = rows.filter { if case .string = $0["decryptedName"] { return true }; return false }.count
                    print("PatientLaunchTrace response=load-patients t=\(ProcessInfo.processInfo.systemUptime) count=\(rows.count) string=\(strings) null=\(rows.filter { $0["decryptedName"] == .null }.count) missing=\(rows.filter { $0["decryptedName"] == nil }.count)")
                }
                #endif
                return page
            })
    }

    func loadPatients() async throws {
        if isDemoMode { return }
        let owner = client.auth.currentUser?.id, epoch = clinicalLoadEpoch
        do { try await loadPatientRecords() }
        catch is CancellationError { throw CancellationError() }
        catch {
            // Offline recovery is explicit; never flash nameless cached rows before a live load.
            if owner != nil, owner == client.auth.currentUser?.id, epoch == clinicalLoadEpoch, !isDemoMode {
                restoreCachedPatientsAfterLoadFailure()
            }
            throw error
        }
    }

    private func loadPatientRecords() async throws {
        if isDemoMode { return }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let nameOwner = nameSync.account
        let epoch = clinicalLoadEpoch
        let nameRevision = nameSync.writeRevision
        let patientRecords = try await loadClinical("load-patients")
        let sessionRecords = try await loadClinical("load-sessions")
        guard epoch == clinicalLoadEpoch else { throw CancellationError() }
        let patientRows = try patientRecords.map { try $0.decode(PatientRow.self) }
        let sessionRows = try sessionRecords.map { try $0.decode(SessionRow.self) }
        let patientSnapshots = Dictionary(uniqueKeysWithValues: patientRecords.map { ($0.id, $0) })
        let sessionSnapshots = Dictionary(uniqueKeysWithValues: sessionRecords.map { ($0.id, $0) })

        // Entering sample mode while a real-clinic refresh is in flight must
        // not replace the sample records with the eventual network response.
        guard !isDemoMode, nameOwner == nameSync.account else { return }

        guard nameRevision == nameSync.writeRevision else { return }
        try nameSync.receivePatientRows(patientRecords)
        await nameSync.refresh(force: true)
        guard epoch == clinicalLoadEpoch, nameOwner == nameSync.account, !isDemoMode else { return }
        var sessionRowsByPatient: [DatabaseID: [SessionRow]] = [:]
        for row in sessionRows {
            sessionRowsByPatient[row.patientID, default: []].append(row)
        }

        // Update existing objects in place instead of replacing them: views
        // hold Patient/Session references across reloads, and replacing the
        // instances splits the object graph — edits land on an object the
        // store no longer shows (or vice versa).
        let existingPatients = patients
        let loadedPatients = patientRows.map { row in
            let patient = existingPatients.first { $0.id == row.id }
                ?? Patient(id: row.id)
            patient.status = (row.active ?? true) ? .active : .inactive
            patient.notes = row.notes ?? ""
            patient.formulation = row.patientFormulation
            patient.loadedClinicalRecord = patientSnapshots[row.id.queryValue]

            let existingSessions = patient.sessions
            patient.sessions = (sessionRowsByPatient[row.id] ?? [])
                .map { sessionRow in
                    let session = existingSessions.first { $0.databaseID == sessionRow.id }
                        ?? Session(databaseID: sessionRow.id)
                    session.loadedClinicalRecord = sessionSnapshots[sessionRow.id.queryValue]
                    session.date = parseDate(sessionRow.sessionDate)
                    session.notes = sessionRow.notes ?? ""
                    session.type = sessionRow.sessionType
                    session.structuredNotes = sessionRow.structuredNotes
                    return session
                }
                .sorted { $0.date < $1.date }
            return patient
        }
        // Resolve the inline field (or older-server fallback) before publishing rows.
        for patient in loadedPatients {
            patient.localName = nameSync.displayed(patient.id.queryValue, legacy: nil)
        }
        #if DEBUG
        print("PatientLaunchTrace server_publish t=\(ProcessInfo.processInfo.systemUptime) count=\(loadedPatients.count) resolved=\(loadedPatients.filter { $0.localName != nil }.count)")
        #endif
        discoveryPatientsLoaded = true
        patients = loadedPatients
        applySynchronizedNames()
        AppLog.store.info("Patients loaded from server: \(patientRows.count), sessions: \(sessionRows.count)")
        saveCachedPatients()
    }

    // MARK: - Patient disk cache

    /// Offline recovery snapshot. Server names are intentionally excluded.
    private static var patientsCacheURL: URL {
        URL.cachesDirectory.appending(path: "patients-cache.json")
    }

    /// Decode without publishing; legacy name reads also use this path.
    private func readCachedPatients() -> [CachedPatient] {
        guard persistPatientCache, nameSync.account != nil,
              let data = try? Data(contentsOf: patientCacheURL),
              let cached = try? JSONDecoder().decode([CachedPatient].self, from: data) else { return [] }
        return cached
    }

    private func restoreCachedPatientsAfterLoadFailure() {
        guard !isDemoMode, patients.isEmpty else { return }
        let cached = readCachedPatients()
        guard !cached.isEmpty else { return }
        // Entries without a database ID (pre-migration cache formats) are
        // dropped: patient identity is always server-assigned, and the next
        // network load restores them anyway.
        #if DEBUG
        print("PatientLaunchTrace cache_publish t=\(ProcessInfo.processInfo.systemUptime) count=\(cached.count)")
        #endif
        patients = cached.compactMap { cachedPatient in
            guard let id = cachedPatient.databaseID else { return nil }
            let patient = Patient(
                id: id,
                firstName: nameSync.hasConfirmed(id.queryValue) ? "" : cachedPatient.firstName,
                lastName: nameSync.hasConfirmed(id.queryValue) ? "" : cachedPatient.lastName,
                status: cachedPatient.active ? .active : .inactive,
                notes: cachedPatient.notes ?? "",
                sessions: cachedPatient.sessions.map {
                    let session = Session(databaseID: $0.databaseID, date: $0.date, notes: $0.notes,
                            type: $0.type, structuredNotes: $0.structuredNotes)
                    session.loadedClinicalRecord = $0.loadedClinicalRecord
                    return session
                }
            )
            patient.formulation = cachedPatient.formulation
            patient.loadedClinicalRecord = cachedPatient.loadedClinicalRecord
            // Offline fallback may use existing local input, but never starts a name request.
            patient.localName = nameSync.displayed(patient.id.queryValue, legacy: try? nameSync.readLegacy?(patient.id.queryValue))
            return patient
        }
        AppLog.store.info("Patients restored from disk cache: \(self.patients.count)")
    }

    /// Writes the current patient list to the cache file. Patient data is
    /// sensitive, so the file is written with complete file protection.
    private func saveCachedPatients() {
        if isDemoMode || !persistPatientCache || !nameSync.migrationComplete { return }
        let snapshot = patients.map { patient in
            CachedPatient(
                loadedClinicalRecord: patient.loadedClinicalRecord.map { ClinicalLoadedRecord(values: $0.values.filter { $0.key != "decryptedName" }) },
                databaseID: patient.id,
                firstName: nameSync.migrationComplete && nameSync.hasConfirmed(patient.id.queryValue) ? "" : patient.firstName,
                lastName: nameSync.migrationComplete && nameSync.hasConfirmed(patient.id.queryValue) ? "" : patient.lastName,
                active: patient.status == .active,
                notes: patient.notes,
                sessions: patient.sessions.map {
                    CachedSession(databaseID: $0.databaseID, date: $0.date, notes: $0.notes,
                                  type: $0.type, structuredNotes: $0.structuredNotes, loadedClinicalRecord: $0.loadedClinicalRecord)
                },
                formulation: patient.formulation
            )
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: patientCacheURL, options: [.atomic, .completeFileProtection])
    }

    /// Removes the cached patient list, e.g. on sign-out.
    func clearCachedPatients() {
        try? FileManager.default.removeItem(at: patientCacheURL)
    }

    /// Clears everything cached for the signed-in user (disk snapshot and all
    /// in-memory data), so nothing leaks into the next session on sign-out.
    func clearAllCaches() {
        nameCreationRecovery = nil
        clinicalLoadEpoch = UUID()
        if isDemoMode {
            clearDemoContent()
            EntitlementState.shared.setLocalDemo(false)
            isDemoMode = false
        }
        clearCachedPatients()
        patients = []
        discoveryPatientsLoaded = false
        questionnairesByPatient = [:]
    }

    /// Removes everything stored locally for the signed-in user — caches,
    /// saved preparations, and the locally kept patient names — used after
    /// the account itself is deleted.
    func accountDeletionPatientIDs() async throws -> [DatabaseID] {
        let rows: [InsertedRow] = try await client.from("Patients").select("id").execute().value
        return rows.map(\.id)
    }

    func wipeLocalData(patientIDs: [DatabaseID]) {
        for id in patientIDs where !DemoData.isDemoID(id) {
            try? identityStore.delete(patientID: id)
            SavedPreparation.delete(for: id)
        }
        clearDemoContent()
        EntitlementState.shared.setLocalDemo(false)
        isDemoMode = false
        clearCachedPatients()
        patients = []
        discoveryPatientsLoaded = false
        questionnairesByPatient = [:]
        // Prefer Settings' pre-sign-out clear; this covers any wipe while
        // still signed in.
        OnboardingStore.shared.clearPersistedStateForActiveUser()
        AppLog.store.notice("Local data wiped after account deletion")
    }

    /// Parses a Postgres `date` value, falling back to timestamp formats in
    /// case the column was created as `timestamp`/`timestamptz`.
    private func parseDate(_ raw: String) -> Date {
        if let date = Self.dateOnlyFormatter.date(from: raw) {
            return date
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: raw) {
            return date
        }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: raw) ?? .now
    }

    @discardableResult
    func addPatient(firstName: String, lastName: String, status: PatientStatus = .active, creationID: UUID = UUID()) async throws -> Patient? {
        try await EntitlementState.shared.requireWrite(localDemo: isDemoMode)
        if !isDemoMode { try nameSync.requireMigrationFinished() }
        if isDemoMode {
            let name = [firstName, lastName]
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !name.isEmpty else { return nil }
            let patient = Patient(
                id: DemoData.makeTutorialPatientID(),
                firstName: firstName,
                lastName: lastName,
                status: status
            )
            DemoClinicStore.saveName(name, for: patient.id)
            patient.localName = name
            patients.append(patient)
            persistDemoClinic()
            AppLog.store.info("Demo patient added: \(patient.id.queryValue, privacy: .public)")
            return patient
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let enteredName = [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
        guard PatientNameRules.valid(enteredName) else { throw NameSyncFailure(code: "invalid_name") }
        let nameOwner = nameSync.account
        if let recovery = nameCreationRecovery, recovery.owner == nameOwner, recovery.creationID == creationID {
            try await nameSync.rememberCreated(recovery.patient.id.queryValue, name: enteredName)
            recovery.patient.localName = enteredName; nameCreationRecovery = nil
            if !patients.contains(where: { $0.id == recovery.patient.id }) { patients.append(recovery.patient) }
            saveCachedPatients(); return recovery.patient
        }
        let encryptedRecord = try await saveEncrypted("save-patient", previous: nil, changes: ["active": .bool(status == .active)])
        let inserted = InsertedRow(id: .text(encryptedRecord.id))

        guard nameOwner == nameSync.account, !isDemoMode else { return nil }
        let patient = Patient(id: inserted.id, firstName: firstName, lastName: lastName, status: status)
        patient.loadedClinicalRecord = encryptedRecord
        // Keep the created ID in memory so a name-only retry cannot create another patient.
        nameCreationRecovery = (nameOwner, creationID, patient)
        try await nameSync.rememberCreated(patient.id.queryValue, name: enteredName)
        nameCreationRecovery = nil
        patient.localName = nameSync.displayed(patient.id.queryValue, legacy: nil)
        patients.append(patient)
        scheduleNameSync()
        AppLog.store.info("Patient added: \(inserted.id.queryValue, privacy: .public)")
        saveCachedPatients()
        return patient
    }

    /// Demo names stay local; real names use the encrypted API under the normal terms flow.
    func renamePatient(_ patient: Patient, firstName: String, lastName: String) async throws {
        try EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id))
        let name = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !name.isEmpty else { return }
        if DemoData.isDemoID(patient.id) {
            DemoClinicStore.saveName(name, for: patient.id)
            patient.localName = name
            patient.firstName = firstName
            patient.lastName = lastName
            persistDemoClinic()
            return
        }
        let exactName = [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
        try await nameSync.edit(patient.id.queryValue, name: exactName)
        patient.localName = exactName
        PatientNameResolver.setDisplayName(exactName, forPatientId: patient.id.queryValue)
    }

    /// Formatter for Postgres `date` columns (no time component).
    private static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// Inserts the session into the `Sessions` table and, on success, attaches
    /// it to the patient with the database ID returned by Supabase.
    func addSession(_ session: Session, for patient: Patient, beforeInsert: (() throws -> Void)? = nil) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id))
        if DemoData.isDemoID(patient.id) {
            textGate.markSafe(session.notes)
            markAnalysisSafe(session.structuredNotes)
            if session.databaseID == nil {
                session.databaseID = .text("demo-session-\(session.id.uuidString)")
            }
            patient.sessions.append(session)
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        try await saveEncryptedSession(session, patient: patient, beforeSave: beforeInsert)
    }

    /// Publish the formulation locally only after the server accepts it.
    func saveFormulation(_ formulation: PatientFormulation, for patient: Patient) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id))
        if DemoData.isDemoID(patient.id) {
            patient.formulation = formulation
            markFormulationSafe(formulation)
            persistDemoClinic()
            return
        }

        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let record = try await saveEncrypted("save-patient", previous: patient.loadedClinicalRecord, id: patient.id,
            changes: ["formulation": try clinicalJSON(formulation)])
        try applyEncryptedPatient(record, to: patient)
    }

    /// Persists notes changes of an already-saved patient.
    func updatePatientNotes(_ patient: Patient) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id))
        if DemoData.isDemoID(patient.id) {
            textGate.markSafe(patient.notes)
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let record = try await saveEncrypted("save-patient", previous: patient.loadedClinicalRecord, id: patient.id,
            changes: ["notes": .string(patient.notes), "active": .bool(patient.status == .active)])
        try applyEncryptedPatient(record, to: patient)
    }

    /// Persists only the active/inactive flag, without touching notes.
    func updatePatientStatus(_ patient: Patient) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id))
        if DemoData.isDemoID(patient.id) {
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let record = try await saveEncrypted("save-patient", previous: patient.loadedClinicalRecord, id: patient.id,
            changes: ["active": .bool(patient.status == .active)])
        try applyEncryptedPatient(record, to: patient)
    }

    /// Persists date and notes changes of an already-saved session.
    func updateSession(_ session: Session, beforeUpdate: (() throws -> Void)? = nil) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: isDemoMode || session.databaseID.map(DemoData.isDemoID) == true)
        if let id = session.databaseID, DemoData.isDemoID(id) {
            textGate.markSafe(session.notes)
            markAnalysisSafe(session.structuredNotes)
            publishSavedSession(session)
            persistDemoClinic()
            return
        }
        // Demo sessions may only have a local UUID until first local save.
        if isDemoMode {
            textGate.markSafe(session.notes)
            markAnalysisSafe(session.structuredNotes)
            publishSavedSession(session)
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }
        guard session.databaseID != nil else { throw PatientStoreError.sessionNotSaved }

        try await saveEncryptedSession(session, beforeSave: beforeUpdate)
    }

    private func publishSavedSession(_ draft: Session) {
        for patient in patients {
            for saved in patient.sessions where saved.id == draft.id ||
                (draft.databaseID != nil && saved.databaseID == draft.databaseID) {
                saved.applySavedContent(from: draft)
            }
        }
    }

    /// Deletes a saved session's row and removes it from its patient.
    func deleteSession(_ session: Session, for patient: Patient) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id) || isDemoMode)
        if DemoData.isDemoID(patient.id) || isDemoMode {
            patient.sessions.removeAll { $0.id == session.id }
            if let sessionID = session.databaseID {
                detachQuestionnaires(from: sessionID, for: patient)
            }
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }
        guard let sessionID = session.databaseID else { throw PatientStoreError.sessionNotSaved }

        // Select the deleted rows back: with row-level security a blocked
        // delete "succeeds" with zero rows, which must not pass as deleted.
        let deleted: [InsertedRow] = try await client.from("Sessions")
            .delete()
            .eq("id", value: sessionID.queryValue)
            .select("id")
            .execute()
            .value
        guard !deleted.isEmpty else {
            AppLog.store.error("Session delete rejected: \(sessionID.queryValue, privacy: .public)")
            throw PatientStoreError.updateRejected
        }

        patient.sessions.removeAll { $0.id == session.id }
        detachQuestionnaires(from: sessionID, for: patient)
        AppLog.store.notice("Session deleted: \(sessionID.queryValue, privacy: .public)")
        saveCachedPatients()
    }

    /// Deletes a patient's row and removes the patient locally, including
    /// the locally stored name and any cached questionnaires and images.
    func deletePatient(_ patient: Patient) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id) || isDemoMode)
        if DemoData.isDemoID(patient.id) || isDemoMode {
            patients.removeAll { $0.id == patient.id }
            questionnairesByPatient[patient.id] = nil
            SavedPreparation.delete(for: patient.id)
            DemoClinicStore.deleteName(for: patient.id)
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let nameOwner = nameSync.account
        nameSync.beginDeletion(patient.id.queryValue)
        var deletionConfirmed = false
        defer { if !deletionConfirmed && nameOwner == nameSync.account { nameSync.cancelDeletion(patient.id.queryValue) } }
        // Select rows back to verify the deletion under RLS.
        let deleted: [InsertedRow] = try await client.from("Patients")
            .delete()
            .eq("id", value: patient.id.queryValue)
            .select("id")
            .execute()
            .value
        guard !deleted.isEmpty else {
            AppLog.store.error("Patient delete rejected: \(patient.id.queryValue, privacy: .public)")
            throw PatientStoreError.updateRejected
        }

        guard nameOwner == nameSync.account else { return }
        deletionConfirmed = true
        nameSync.remove(patient.id.queryValue)
        questionnairesByPatient[patient.id] = nil
        try? identityStore.delete(patientID: patient.id)
        patients.removeAll { $0.id == patient.id }
        AppLog.store.notice("Patient deleted: \(patient.id.queryValue, privacy: .public)")
        saveCachedPatients()
    }

    /// Session questionnaires stay in patient history after the session is
    /// deleted; the database sets `session_id` to NULL.
    private func detachQuestionnaires(from sessionID: DatabaseID, for patient: Patient) {
        guard var cached = questionnairesByPatient[patient.id] else { return }
        cached = cached.map { record in
            guard record.sessionID == sessionID else { return record }
            return CompletedQuestionnaire(
                databaseID: record.databaseID,
                sessionID: nil,
                answeredDate: record.answeredDate,
                questionnaire: record.questionnaire,
                createdBy: record.createdBy
            )
        }
        questionnairesByPatient[patient.id] = cached
    }

    /// Saves a completed combined mood questionnaire for a session as a
    /// patient-level CombinedMood row linked to that session.
    func saveQuestionnaire(_ questionnaire: CombinedMoodQuestionnaire,
                           for patient: Patient,
                           session: Session) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id) || isDemoMode)
        guard let sessionID = session.databaseID else { throw PatientStoreError.sessionNotSaved }
        let existingID = questionnairesByPatient[patient.id]?
            .first { $0.sessionID == sessionID }?
            .databaseID
        try await saveQuestionnaire(
            questionnaire,
            for: patient,
            answeredDate: session.date,
            sessionID: sessionID,
            existingID: existingID
        )
    }

    /// Saves a patient-level questionnaire. New standalone rows are inserted;
    /// existing rows are updated by CombinedMood `id`. `sessionID` is optional.
    func saveQuestionnaire(_ questionnaire: CombinedMoodQuestionnaire,
                           for patient: Patient,
                           answeredDate: Date,
                           sessionID: DatabaseID?,
                           existingID: DatabaseID? = nil) async throws {
        try await TelemetryMeasure.run(.submission, form: .questionnaire) { [self] in
            try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id) || isDemoMode)
            if let existingID, cachedQuestionnaires(for: patient)?.contains(where: { $0.databaseID == existingID && $0.isPatientSubmitted }) == true { throw PatientStoreError.updateRejected }
            let clinicalDate = min(answeredDate, Date.now)
            if DemoData.isDemoID(patient.id) || isDemoMode {
                let previousSessionID = existingID.flatMap { id in
                    questionnairesByPatient[patient.id]?.first { $0.databaseID == id }?.sessionID
                }
                let record = CompletedQuestionnaire(
                    databaseID: existingID ?? .text("demo-q-\(UUID().uuidString)"),
                    sessionID: sessionID,
                    answeredDate: clinicalDate,
                    questionnaire: questionnaire
                )
                upsertCachedQuestionnaire(record, for: patient, replacing: existingID)
                syncSessionQuestionnaire(
                    questionnaire,
                    for: patient,
                    sessionID: sessionID,
                    previousSessionID: previousSessionID
                )
                persistDemoClinic()
                return
            }
            guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

            let previous = existingID.flatMap { id in questionnairesByPatient[patient.id]?.first { $0.databaseID == id } }
            let notes = QuestionnaireNotes(gad7: questionnaire.gad7Notes, phq9: questionnaire.phq9Notes, interference: questionnaire.interferenceNote)
            var changes: [String: AnyJSON] = ["session_id": sessionID.map { .string($0.queryValue) } ?? .null,
                "answered_date": .string(Self.dateOnlyFormatter.string(from: clinicalDate)),
                "gad7_answers": try clinicalJSON(questionnaire.gad7Answers.compactMap { $0 }),
                "phq9_answers": try clinicalJSON(questionnaire.phq9Answers.compactMap { $0 }),
                "interference_level": try clinicalJSON(questionnaire.interferenceLevel), "combined_notes": try clinicalJSON(notes)]
            if let previous, previous.questionnaire.gad7Notes == questionnaire.gad7Notes,
                previous.questionnaire.phq9Notes == questionnaire.phq9Notes, previous.questionnaire.interferenceNote == questionnaire.interferenceNote { changes.removeValue(forKey: "combined_notes") }
            if existingID == nil { changes["patient_id"] = .string(patient.id.queryValue.lowercased()) }
            let saved = try await saveEncrypted("save-questionnaire", previous: previous?.loadedClinicalRecord, id: existingID, changes: changes)
            let row = try saved.decode(QuestionnaireRow.self)
            var value = CombinedMoodQuestionnaire()
            value.gad7Answers = Self.paddedAnswers(row.gad7Answers, count: 7)
            value.phq9Answers = Self.paddedAnswers(row.phq9Answers, count: 9)
            value.interferenceLevel = row.interferenceLevel
            value.gad7Notes = Self.paddedNotes(row.combinedNotes?.gad7, count: 7)
            value.phq9Notes = Self.paddedNotes(row.combinedNotes?.phq9, count: 9)
            value.interferenceNote = row.combinedNotes?.interference ?? ""
            let completed = CompletedQuestionnaire(databaseID: row.id, sessionID: row.sessionID,
                answeredDate: row.answeredDate.map(parseDate) ?? clinicalDate, questionnaire: value,
                createdBy: row.createdBy, loadedClinicalRecord: saved)
            upsertCachedQuestionnaire(completed, for: patient, replacing: existingID)
            syncSessionQuestionnaire(value, for: patient, sessionID: row.sessionID, previousSessionID: previous?.sessionID)
            saveCachedPatients()
            return

        }
    }

    private func upsertCachedQuestionnaire(
        _ record: CompletedQuestionnaire,
        for patient: Patient,
        replacing existingID: DatabaseID?
    ) {
        var cached = questionnairesByPatient[patient.id] ?? []
        if let existingID {
            cached.removeAll { $0.databaseID == existingID }
        }
        if let sessionID = record.sessionID {
            cached.removeAll { $0.sessionID == sessionID && $0.databaseID != record.databaseID }
        }
        cached.append(record)
        cached.sort { $0.answeredDate > $1.answeredDate }
        questionnairesByPatient[patient.id] = cached
    }

    private func syncSessionQuestionnaire(
        _ questionnaire: CombinedMoodQuestionnaire,
        for patient: Patient,
        sessionID: DatabaseID?,
        previousSessionID: DatabaseID?
    ) {
        if let previousSessionID, previousSessionID != sessionID,
           let previous = patient.sessions.first(where: { $0.databaseID == previousSessionID }) {
            previous.questionnaire = CombinedMoodQuestionnaire()
        }
        if let sessionID,
           let session = patient.sessions.first(where: { $0.databaseID == sessionID }) {
            session.questionnaire = questionnaire
        }
    }

    /// Deletes a questionnaire by CombinedMood record ID.
    func deleteQuestionnaire(_ record: CompletedQuestionnaire, for patient: Patient) async throws {
        guard !record.isPatientSubmitted else { throw PatientStoreError.updateRejected }
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id) || isDemoMode)
        if DemoData.isDemoID(patient.id) || isDemoMode {
            questionnairesByPatient[patient.id]?.removeAll { $0.databaseID == record.databaseID }
            if let sessionID = record.sessionID,
               let session = patient.sessions.first(where: { $0.databaseID == sessionID }) {
                session.questionnaire = CombinedMoodQuestionnaire()
            }
            persistDemoClinic()
            return
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }

        let deleted: [InsertedRow] = try await client.from(CombinedMoodQuestionnaire.tableName)
            .delete()
            .eq("id", value: record.databaseID.queryValue)
            .eq("created_by", value: "therapist")
            .select("id")
            .execute()
            .value
        guard !deleted.isEmpty else {
            AppLog.store.error("Questionnaire delete rejected: \(record.databaseID.queryValue, privacy: .public)")
            throw PatientStoreError.updateRejected
        }

        questionnairesByPatient[patient.id]?.removeAll { $0.databaseID == record.databaseID }
        if let sessionID = record.sessionID,
           let session = patient.sessions.first(where: { $0.databaseID == sessionID }) {
            session.questionnaire = CombinedMoodQuestionnaire()
        }
        AppLog.store.notice("Questionnaire deleted: \(record.databaseID.queryValue, privacy: .public)")
    }

    /// Deletes a session's saved questionnaire row and removes it from the cache.
    func deleteQuestionnaire(for patient: Patient, session: Session) async throws {
        try await EntitlementState.shared.requireWrite(localDemo: DemoData.isDemoID(patient.id) || isDemoMode)
        guard let sessionID = session.databaseID else { throw PatientStoreError.sessionNotSaved }
        guard let record = questionnairesByPatient[patient.id]?.first(where: { $0.sessionID == sessionID }) else {
            throw PatientStoreError.updateRejected
        }
        try await deleteQuestionnaire(record, for: patient)
    }

    /// Loads all saved questionnaires of a patient, newest first, and
    /// refreshes the cache.
    func loadQuestionnaires(for patient: Patient) async throws -> [CompletedQuestionnaire] {
        if isDemoMode || DemoData.isDemoID(patient.id) {
            return questionnairesByPatient[patient.id] ?? []
        }
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }
        let patientID = patient.id

        let records = try await loadClinical("load-questionnaires", patient: patientID.queryValue)
        let rows = try records.map { try $0.decode(QuestionnaireRow.self) }
        let snapshots = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })

        let questionnaires = rows.map { row in
            var questionnaire = CombinedMoodQuestionnaire()
            questionnaire.gad7Answers = Self.paddedAnswers(row.gad7Answers, count: L10n.gad7Questions.count)
            questionnaire.phq9Answers = Self.paddedAnswers(row.phq9Answers, count: L10n.phq9Questions.count)
            questionnaire.interferenceLevel = row.interferenceLevel
            questionnaire.gad7Notes = Self.paddedNotes(row.combinedNotes?.gad7, count: L10n.gad7Questions.count)
            questionnaire.phq9Notes = Self.paddedNotes(row.combinedNotes?.phq9, count: L10n.phq9Questions.count)
            questionnaire.interferenceNote = row.combinedNotes?.interference ?? ""
            return CompletedQuestionnaire(
                databaseID: row.id,
                sessionID: row.sessionID,
                answeredDate: row.answeredDate.map(parseDate) ?? .now,
                questionnaire: questionnaire,
                createdBy: row.createdBy,
                loadedClinicalRecord: snapshots[row.id.queryValue]
            )
        }.sorted { $0.answeredDate > $1.answeredDate }
        questionnairesByPatient[patientID] = questionnaires
        return questionnaires
    }

    /// Fits a stored notes array to the expected question count.
    private static func paddedNotes(_ values: [String]?, count: Int) -> [String] {
        var result = values ?? []
        if result.count > count {
            result.removeLast(result.count - count)
        } else if result.count < count {
            result.append(contentsOf: Array(repeating: "", count: count - result.count))
        }
        return result
    }

    /// Fits a stored answers array to the expected question count, padding
    /// missing slots with `nil` so old or malformed rows still display.
    private static func paddedAnswers(_ values: [Int]?, count: Int) -> [Int?] {
        var result: [Int?] = (values ?? []).map { $0 }
        if result.count > count {
            result.removeLast(result.count - count)
        } else if result.count < count {
            result.append(contentsOf: Array(repeating: nil, count: count - result.count))
        }
        return result
    }
}
