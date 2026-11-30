import Foundation
import Supabase

struct ArrowStep: Codable, Equatable { var question = "ומה המשמעות של זה לגביך?"; var answer = "" }
struct ArrowDocument: Codable, Equatable {
    var event = ""
    var steps = [ArrowStep()]
    var core_belief: String? = nil
    var isValid: Bool { event.unicodeScalars.count <= 10000 && steps.count <= 50 && steps.allSatisfy { !$0.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.question.unicodeScalars.count <= 1000 && $0.answer.unicodeScalars.count <= 3000 } && (core_belief?.unicodeScalars.count ?? 0) <= 500 }
    var json: AnyJSON { .object(["event": .string(event), "steps": .array(steps.map { .object(["question": .string($0.question), "answer": .string($0.answer)]) }), "core_belief": core_belief.map(AnyJSON.string) ?? .null]) }
}
struct ArrowMetadata: Decodable, Identifiable { let id: String; let created_at: String }
struct ArrowRecord: Decodable { let id: String; let patient_id: String; let revision: String; let created_at: String; let updated_at: String; let document: ArrowDocument }
struct ArrowList: Decodable { let worksheets: [ArrowMetadata] }
enum ArrowRequest {
    static func body(action: String, patient: String, id: String? = nil, revision: String? = nil, document: ArrowDocument? = nil) throws -> [String: AnyJSON] {
        guard ["list", "load", "save"].contains(action) else { throw ConceptFailure.invalid }
        var body: [String: AnyJSON] = ["action": .string(action), "patient_id": .string(patient.lowercased())]
        if action != "list" { guard let id else { throw ConceptFailure.invalid }; body["id"] = .string(id.lowercased()) }
        if action == "save" { guard let document, document.isValid else { throw ConceptFailure.invalid }; body["expected_revision"] = revision.map(AnyJSON.string) ?? .null; body["document"] = document.json }
        return body
    }
    @MainActor static func list(_ client: SupabaseClient, patient: String) async throws -> [ArrowMetadata] {
        let owner = client.auth.currentUser?.id
        guard owner != nil else { throw ConceptFailure.access }
        let result: ArrowList = try await client.functions.invoke("patient-downward-arrow", options: .init(body: body(action: "list", patient: patient)))
        guard owner == client.auth.currentUser?.id, !Task.isCancelled else { throw CancellationError() }
        return result.worksheets.sorted { $0.created_at > $1.created_at }
    }
    @MainActor static func record(_ client: SupabaseClient, action: String, patient: String, id: String, revision: String? = nil, document: ArrowDocument? = nil) async throws -> ArrowRecord {
        let owner = client.auth.currentUser?.id
        guard owner != nil else { throw ConceptFailure.access }
        if action == "save" { try await EntitlementState.shared.requireWrite() }
        do {
            let result: ArrowRecord = try await client.functions.invoke("patient-downward-arrow", options: .init(body: body(action: action, patient: patient, id: id, revision: revision, document: document)))
            guard owner == client.auth.currentUser?.id, !Task.isCancelled else { throw CancellationError() }
            guard result.id.lowercased() == id.lowercased(), result.patient_id.lowercased() == patient.lowercased(), !result.revision.isEmpty, result.document.isValid else { throw ConceptFailure.failed }
            return result
        } catch let e as FunctionsError {
            if case let .httpError(status, _) = e { if status == 409 { throw ConceptFailure.conflict }; if status == 401 || status == 403 { throw ConceptFailure.access } }
            throw ConceptFailure.failed
        }
    }
}
