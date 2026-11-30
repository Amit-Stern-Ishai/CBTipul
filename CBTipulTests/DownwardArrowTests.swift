import Foundation
import Supabase
import Testing
@testable import CBTipul
struct DownwardArrowTests {
 @Test func partialAndStableRetry() throws {
  let draft=ArrowDocument();#expect(draft.isValid)
  let first=try ArrowRequest.body(action:"save",patient:"patient",id:"stable",document:draft)
  let retry=try ArrowRequest.body(action:"save",patient:"patient",id:"stable",document:draft)
  #expect(first==retry)
  let json=try JSONSerialization.jsonObject(with:JSONEncoder().encode(first)) as! [String:Any]
  #expect(json["expected_revision"] is NSNull);#expect((json["document"] as! [String:Any])["core_belief"] is NSNull)
 }
 @Test func orderAndIndependentQuestions(){var draft=ArrowDocument();draft.steps.append(ArrowStep(question:"second",answer:"b"));draft.steps[0].question="first";#expect(draft.steps.map(\.question)==["first","second"]);#expect(draft.isValid);draft.steps[0].question=" ";#expect(!draft.isValid)}
 @Test func canonicalIdentityAcrossSaveAndRecovery() throws {
  let id = UUID(uuidString: "ABCDEFAB-CDEF-4ABC-8DEF-ABCDEFABCDEF")!.uuidString
  for action in ["list", "load", "save"] {
   let body = try ArrowRequest.body(action: action, patient: id, id: id, revision: "Opaque-Revision", document: ArrowDocument())
   #expect(body["patient_id"] == .string(id.lowercased()))
   if action != "list" { #expect(body["id"] == .string(id.lowercased())) }
   if action == "save" { #expect(body["expected_revision"] == .string("Opaque-Revision")) }
  }
 }
 @Test func limits(){var d=ArrowDocument();d.event=String(repeating:"x",count:10001);#expect(!d.isValid);d=ArrowDocument();d.core_belief=String(repeating:"x",count:501);#expect(!d.isValid);d=ArrowDocument();d.steps=Array(repeating:ArrowStep(),count:51);#expect(!d.isValid)}
}
