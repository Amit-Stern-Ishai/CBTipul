import Foundation
import Supabase

struct IntakeAnswer: Codable, Equatable { var answer = ""; var status = "unanswered" }
struct IntakeDocument: Codable, Equatable {
 var template_version = 1; var answers: [String:IntakeAnswer] = [:]
 var unanswered:[IntakeQuestion] { intakeQuestions.filter { answer($0.id).status != "not_applicable" && answer($0.id).answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty } }
 func answer(_ id:String) -> IntakeAnswer { answers[id] ?? IntakeAnswer() }
 var valid: Bool { template_version == 1 && answers.count <= 100 && answers.allSatisfy { $0.value.answer.utf16.count <= 10000 && intakeStatuses.contains($0.value.status) } }
 mutating func apply(_ p:IntakeProposal, snapshot:IntakeDocument, text:String) throws {
  let current = answer(p.question_id)
  guard current == snapshot.answer(p.question_id) else { throw IntakeFailure.changed }
  guard intakeQuestions.contains(where: { $0.id == p.question_id && !$0.manual }), p.kind != "conflict", current.status != "not_applicable", p.kind != "fill" || current.answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw IntakeFailure.failed }
  let value = text.trimmingCharacters(in:.whitespacesAndNewlines)
  guard !value.isEmpty else { throw IntakeFailure.failed }
  let result = p.kind == "append" && !current.answer.isEmpty ? current.answer + "\n\n" + value : value
  guard result.utf16.count <= 10000 else { throw IntakeFailure.large }
  answers[p.question_id] = IntakeAnswer(answer:result,status:current.status == "follow_up" ? "follow_up" : "answered")
 }
}
let intakeStatuses = ["unanswered","answered","follow_up","not_applicable"]
let intakeStatusLabels = ["טרם נענה","נענה","לחזור לזה","לא רלוונטי"]
struct IntakeRecord: Decodable { let patient_id:String; let document:IntakeDocument?; let revision:String?; let created_at:String?; let updated_at:String? }
struct IntakeProposal: Decodable, Identifiable { let question_id:String; let kind:String; let text:String; let excerpt:String; var id:String { question_id } }
struct IntakeSuggestions: Decodable { let proposals:[IntakeProposal] }
enum IntakeFailure: Error { case conflict, changed, history, contract, summary, emptySummary, missingSession, large, access, usage, failed
 var message:String { switch self {case .history:return "כדי לקבל הצעות, יש לשמור לפחות סיכום מפגש אחד.";case .contract:return "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";case .conflict:return "האינטייק השתנה במכשיר אחר. השינויים שלכם נשארו כאן.";case .changed:return "התשובה השתנתה מאז הבקשה. עיינו בה שוב ובקשו הצעות מחדש.";case .summary:return "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";case .emptySummary:return "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";case .missingSession:return "שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";case .large:return "הטקסט ארוך מדי. יש לקצר ולנסות שוב.";case .access:return "אין כרגע הרשאה לפעולה זו.";case .usage:return "לא ניתן לקבל הצעות כרגע בגלל מגבלת שימוש. אפשר להמשיך ידנית ולנסות בהמשך.";case .failed:return "הפעולה לא הושלמה. השינויים נשארו כאן. אפשר לנסות שוב."} }
}
enum IntakeRequest {
 static func suggestionBody(patient:String, document:IntakeDocument) throws -> [String:AnyJSON] {
  guard document.valid else { throw IntakeFailure.large }
  return ["patient_id":.string(patient.lowercased()),"document":try JSONDecoder().decode(AnyJSON.self,from:JSONEncoder().encode(document))]
 }

 static func body(_ action:String, patient:String, revision:String?, document:IntakeDocument) throws -> [String:AnyJSON] {
  guard document.valid else { throw IntakeFailure.large }
  var b:[String:AnyJSON] = ["action":.string(action),"patient_id":.string(patient.lowercased())]
  if action == "save" { b["expected_revision"] = revision.map(AnyJSON.string) ?? .null; b["document"] = try JSONDecoder().decode(AnyJSON.self,from:JSONEncoder().encode(document)) };return b
 }
 @MainActor static func invoke<T:Decodable>(_ client:SupabaseClient, endpoint:String, body:[String:AnyJSON]) async throws -> T {
  let owner = client.auth.currentUser?.id
  guard owner != nil, EntitlementState.shared.role == .therapist else { throw IntakeFailure.access }
  do { let r:T = try await client.functions.invoke(endpoint,options:.init(body:body)); guard owner == client.auth.currentUser?.id, !Task.isCancelled else { throw CancellationError() };return r }
  catch let e as FunctionsError { if case let .httpError(status,data) = e { let code = (try? JSONDecoder().decode([String:AnyJSON].self,from:data))?["error"]
   if code == .string("saved_summaries_required") { throw IntakeFailure.history };if code == .string("invalid_request") { throw IntakeFailure.contract };if code == .string("revision_conflict") { throw IntakeFailure.conflict };if code == .string("saved_summary_required") { throw IntakeFailure.summary };if status == 413 { throw IntakeFailure.large };if status == 429 { throw IntakeFailure.usage };if status == 401 || status == 403 { throw IntakeFailure.access }
  };throw IntakeFailure.failed }
 }
 @MainActor static func loadSave(_ client:SupabaseClient,action:String,patient:String,revision:String?,document:IntakeDocument) async throws -> IntakeRecord {
  let owner = client.auth.currentUser?.id
  if action == "save" { try await EntitlementState.shared.requireWrite() }
  guard owner != nil, owner == client.auth.currentUser?.id, !Task.isCancelled else { throw CancellationError() }
  let r:IntakeRecord = try await invoke(client,endpoint:"patient-intake",body:body(action,patient:patient,revision:revision,document:document))
  guard r.patient_id.lowercased() == patient.lowercased(), r.document == nil || (r.document!.valid && r.revision?.isEmpty == false) else { throw IntakeFailure.failed };return r
 }
 @MainActor static func suggestions(_ client:SupabaseClient,patient:String,document:IntakeDocument,isCurrent:()->Bool) async throws -> [IntakeProposal] {
  let payload = try suggestionBody(patient:patient,document:document)
  guard await AIDataSharingConsentStore.shared.requireConsent() else { throw AIDataSharingConsentDeclinedError() }
  guard isCurrent() else { throw CancellationError() }
  try await EntitlementState.shared.requireWrite()
  guard isCurrent() else { throw CancellationError() }
  let r:IntakeSuggestions = try await invoke(client,endpoint:"suggest-intake-answers",body:payload)
  guard r.proposals.count <= 28,Set(r.proposals.map(\.id)).count == r.proposals.count,r.proposals.allSatisfy({ p in intakeQuestions.contains { $0.id == p.id && !$0.manual } && ["fill","append","conflict"].contains(p.kind) && !p.text.isEmpty && p.text.utf16.count <= 1500 && !p.excerpt.isEmpty && p.excerpt.utf16.count <= 500 }) else { throw IntakeFailure.failed };return r.proposals
 }
}
