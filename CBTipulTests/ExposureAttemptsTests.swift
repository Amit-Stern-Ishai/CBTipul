import Foundation
import Supabase
import Testing
@testable import CBTipul
struct ExposureAttemptsTests {
 @Test func identityAndStableRetry() { let a=PracticeRequest.body("save_situation",patient:nil,id:"same",document:PracticeSituation().json);#expect(a["patient_id"] == nil);#expect(a == PracticeRequest.body("save_situation",patient:nil,id:"same",document:PracticeSituation().json));#expect(PracticeRequest.body("list",patient:"selected")["patient_id"] == .string("selected")) }
 @Test func independentPartAndZero() throws { var b=PracticeBefore();b.feelings=[DiaryFeeling(name:"חשש",intensity:0)];let body=PracticeRequest.body("save_before",patient:nil,id:"same",document:b.json);let j=try JSONSerialization.jsonObject(with:JSONEncoder().encode(body)) as! [String:Any];#expect(j["expected_revision"] is NSNull);let d=j["document"] as! [String:Any];#expect(d["date"] is NSNull);#expect((d["feelings"] as! [[String:Any]])[0]["intensity"] as? Int == 0);#expect(d["situation"] == nil);#expect(d["after"] == nil) }
 @Test func listWithoutForms() throws {let text="""
 {"attempts":[{"id":"a","patient_id":"p","created_at":"t","updated_at":"t","situation":{"text":"snapshot","hierarchy_item_id":null},"situation_revision":"s","before_revision":null,"after_revision":null}],"next_cursor":{"id":"a","created_at":"t"}}
 """;let p=try JSONDecoder().decode(PracticePage.self,from:Data(text.utf8));#expect(p.attempts[0].before == nil);#expect(p.next_cursor?.id == "a")}
}
