import Foundation
import Supabase

struct PracticeSituation: Codable, Equatable {
 var text: String = ""
 var hierarchy_item_id: String? = nil
 var json: AnyJSON { .object([
 "text": .string(text),
 "hierarchy_item_id": hierarchy_item_id.map { .string($0.lowercased()) } ?? .null,
]) }
}
struct PracticeBefore: Codable, Equatable {
 var date: String? = nil
 var automatic_thoughts: [String] = []
 var feelings: [DiaryFeeling] = []
 var thinking_errors: [String] = []
 var alternative_thoughts: [String] = []
 var rational_response: String = ""
 var behavioral_goal: String = ""
 var json: AnyJSON { .object([
 "date": date.map(AnyJSON.string) ?? .null,
 "automatic_thoughts": .array(automatic_thoughts.map(AnyJSON.string)),
 "feelings": .array(feelings.map { .object(["name": .string($0.name), "intensity": .integer($0.intensity)]) }),
 "thinking_errors": .array(thinking_errors.map(AnyJSON.string)),
 "alternative_thoughts": .array(alternative_thoughts.map(AnyJSON.string)),
 "rational_response": .string(rational_response),
 "behavioral_goal": .string(behavioral_goal),
]) }
}
struct PracticeAfter: Codable, Equatable {
 var date: String? = nil
 var goals_achieved: String = ""
 var predictions_observed: String = ""
 var reframing_help: String = ""
 var unexpected_thoughts_and_response: String = ""
 var lessons_learned: String = ""
 var json: AnyJSON { .object([
 "date": date.map(AnyJSON.string) ?? .null,
 "goals_achieved": .string(goals_achieved),
 "predictions_observed": .string(predictions_observed),
 "reframing_help": .string(reframing_help),
 "unexpected_thoughts_and_response": .string(unexpected_thoughts_and_response),
 "lessons_learned": .string(lessons_learned),
]) }
}
struct PracticeOption: Decodable, Identifiable { let id: String; let situation: String }
struct PracticeCursor: Codable, Equatable { let id: String; let created_at: String }
struct PracticeRecord: Decodable, Identifiable {
 let id: String; let patient_id: String; let created_at: String; let updated_at: String
 let situation: PracticeSituation
 let before: PracticeBefore?; let after: PracticeAfter?
 let situation_revision: String; let before_revision: String?; let after_revision: String?
}
struct PracticePage: Decodable { let attempts: [PracticeRecord]; let next_cursor: PracticeCursor? }
struct PracticeOptions: Decodable { let items: [PracticeOption] }
enum PracticeFailure: Error { case conflict, hierarchy, access, failed }
enum PracticeRequest {
 static func body(_ action: String, patient: String?, id: String? = nil, revision: String? = nil, document: AnyJSON? = nil, cursor: PracticeCursor? = nil) -> [String: AnyJSON] {
  var b: [String: AnyJSON] = ["action": .string(action)]
  if let patient { b["patient_id"] = .string(patient.lowercased()) }; if let id { b["attempt_id"] = .string(id.lowercased()) }
  if action.hasPrefix("save_") { b["expected_revision"] = revision.map(AnyJSON.string) ?? .null; b["document"] = document }
  if let cursor { b["cursor"] = .object(["id": .string(cursor.id.lowercased()), "created_at": .string(cursor.created_at)]) }; return b
 }
 @MainActor static func call<T: Decodable>(_ client: SupabaseClient, _ body: [String: AnyJSON]) async throws -> T {
  guard let owner = client.auth.currentUser?.id else { throw PracticeFailure.access }
  do { let result: T = try await client.functions.invoke("patient-exposure-attempts", options: .init(body: body)); guard !Task.isCancelled, owner == client.auth.currentUser?.id else { throw CancellationError() }; return result }
  catch let e as FunctionsError { if case let .httpError(status,data) = e { let code = (try? JSONDecoder().decode([String:AnyJSON].self,from:data))?["error"]; if code == .string("revision_conflict") { throw PracticeFailure.conflict }; if code == .string("hierarchy_changed") { throw PracticeFailure.hierarchy }; if status == 401 || status == 403 { throw PracticeFailure.access } }; throw PracticeFailure.failed }
 }
 @MainActor static func list(_ client: SupabaseClient, patient: String?) async throws -> [PracticeRecord] {
  var cursor: PracticeCursor?; var rows: [PracticeRecord] = []; var seen = Set<String>()
  repeat { let page: PracticePage = try await call(client,body("list",patient:patient,cursor:cursor)); rows += page.attempts; cursor = page.next_cursor; if let cursor { guard seen.insert(cursor.id + cursor.created_at).inserted else { throw PracticeFailure.failed } } } while cursor != nil
  return rows.sorted { $0.created_at > $1.created_at }
 }
 @MainActor static func record(_ client: SupabaseClient, action: String = "load", patient: String?, id: String, revision: String? = nil, document: AnyJSON? = nil) async throws -> PracticeRecord {
  let r: PracticeRecord = try await call(client,body(action,patient:patient,id:id,revision:revision,document:document)); guard r.id.lowercased() == id.lowercased(), patient == nil || r.patient_id.lowercased() == patient?.lowercased() else { throw PracticeFailure.failed }; return r
 }
}
