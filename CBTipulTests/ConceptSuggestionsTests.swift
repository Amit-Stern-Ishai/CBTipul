import Foundation
import Testing
@testable import CBTipul
struct ConceptSuggestionsTests {
 @Test func allSectionsIncludeUnsavedDraft() throws {
  var draft=ConceptDocument();draft.core_beliefs=["unsaved"]
  for section in ConceptSection.allCases {
   let request=ConceptSuggestionRequest(patient_id:"selected",section:section.rawValue,document:draft,patient_context:"full context")
   let json=try JSONSerialization.jsonObject(with:JSONEncoder().encode(request)) as! [String:Any]
   #expect(json["patient_id"] as? String == "selected");#expect(json["section"] as? String == section.rawValue)
   let doc=json["document"] as! [String:[String]];#expect(doc.count==5);#expect(doc["core_beliefs"]==["unsaved"])
  }
 }
 @Test func objectContract() throws {
  let data=Data(#"{"suggestions":[{"text":"a","rationale":"why a"},{"text":"b","rationale":"why b"}]}"#.utf8)
  let values=try JSONDecoder().decode(ConceptSuggestionsResponse.self,from:data).validated()
  #expect(values.map(\.rationale)==["why a","why b"])
  var doc=ConceptDocument();doc.core_beliefs=values.map(\.text)
  let encoded=String(data:try JSONEncoder().encode(doc),encoding:.utf8)!
  #expect(!encoded.contains("rationale"));#expect(!encoded.contains("why a"))
  #expect(throws:(any Error).self){try JSONDecoder().decode(ConceptSuggestionsResponse.self,from:Data(#"{"suggestions":["old"]}"#.utf8))}
 }
 @Test func responses() throws {
  #expect(try ConceptSuggestionsResponse(suggestions:[]).validated().isEmpty)
  #expect(try ConceptSuggestionsResponse(suggestions:[ConceptSuggestion(text:"a",rationale:"first"),ConceptSuggestion(text:"a",rationale:"second")]).validated()==[ConceptSuggestion(text:"a",rationale:"first")])
  #expect(throws:(any Error).self){try ConceptSuggestionsResponse(suggestions:Array(repeating:ConceptSuggestion(text:"a",rationale:"why"),count:5)).validated()}
 }
}
