import Foundation
import Supabase
import Testing
@testable import CBTipul
struct IntakeTests {
 @Test func patientHistoryRequestAndUnanswered() throws {
  var d=IntakeDocument();d.answers["reason_now"]=IntakeAnswer(answer:"unsaved intake",status:"follow_up")
  let body=try IntakeRequest.suggestionBody(patient:"PATIENT",document:d)
  #expect(Set(body.keys) == Set(["patient_id","document"]))
  #expect(try JSONDecoder().decode(IntakeDocument.self,from:JSONEncoder().encode(body["document"]!)) == d)
  #expect(!d.unanswered.contains{$0.id=="reason_now"})
  d.answers["reason_now"]=IntakeAnswer(answer:"  \n ",status:"answered")
  #expect(d.unanswered.contains{$0.id=="reason_now"})
  d.answers["reason_now"]?.status="not_applicable"
  #expect(!d.unanswered.contains{$0.id=="reason_now"})
  d.answers["reason_now"]?.status="follow_up"
  #expect(d.unanswered.contains{$0.id=="reason_now"})
 }

 @Test func templateAndPartialSave() throws { #expect(intakeQuestions.count == 34);#expect(Set(intakeQuestions.map(\.id)).count == 34);#expect(intakeQuestions.filter(\.manual).count == 6);var d=IntakeDocument();d.answers["reason_now"]=IntakeAnswer(answer:"טקסט שנשמר",status:"follow_up");let b=try IntakeRequest.body("save",patient:"ABCDEFAB-CDEF-4ABC-8DEF-ABCDEFABCDEF",revision:nil,document:d);#expect(b["expected_revision"] == .null);#expect(b["patient_id"] == .string("abcdefab-cdef-4abc-8def-abcdefabcdef"));#expect(try JSONDecoder().decode(IntakeDocument.self,from:JSONEncoder().encode(d)) == d) }
 @Test func appendAndStaleField() throws {var d=IntakeDocument();d.answers["reason_now"]=IntakeAnswer(answer:"מקור",status:"follow_up");let snapshot=d;let p=IntakeProposal(question_id:"reason_now",kind:"append",text:"חדש",excerpt:"תימוכין");try d.apply(p,snapshot:snapshot,text:p.text);#expect(d.answer("reason_now").answer == "מקור\n\nחדש");#expect(d.answer("reason_now").status == "follow_up");#expect(snapshot.answer("reason_now").answer == "מקור");#expect(throws:(any Error).self){try d.apply(p,snapshot:snapshot,text:p.text)} }
 @Test func fillConflictAndManual() throws {var d=IntakeDocument();let original=d;try d.apply(IntakeProposal(question_id:"reason_now",kind:"fill",text:"חדש",excerpt:"מקור"),snapshot:original,text:"חדש");#expect(d.answer("reason_now").status == "answered");for p in [IntakeProposal(question_id:"reason_now",kind:"conflict",text:"סתירה",excerpt:"מקור"),IntakeProposal(question_id:"patient_words",kind:"fill",text:"ציטוט",excerpt:"מקור")]{let snapshot=d;#expect(throws:(any Error).self){try d.apply(p,snapshot:snapshot,text:p.text)}} }
}
