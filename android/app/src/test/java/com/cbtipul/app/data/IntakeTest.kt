package com.cbtipul.app.data
import org.junit.Test
import org.junit.Assert.*
import kotlinx.serialization.json.*
class IntakeTest {
 @Test fun patientHistoryRequestAndUnanswered(){
  val d=IntakeDocument(answers=mapOf("reason_now" to IntakeAnswer("unsaved intake","follow_up")))
  val body=IntakeContract.suggestionBody("PATIENT",d)
  assertEquals(setOf("patient_id","document"),body.keys)
  assertEquals(d,IntakeContract.json.decodeFromJsonElement<IntakeDocument>(body.getValue("document")))
  assertFalse(d.unanswered().any{it.id=="reason_now"})
  for(status in listOf("answered","follow_up","unanswered","not_applicable")){
   val blank=d.copy(answers=mapOf("reason_now" to IntakeAnswer(" \n ",status)))
   assertEquals(status!="not_applicable",blank.unanswered().any{it.id=="reason_now"})
  }
 }

 @Test fun templateAndPartial(){assertEquals(34,intakeQuestions.size);assertEquals(34,intakeQuestions.map{it.id}.distinct().size);assertEquals(6,intakeQuestions.count{it.manual});val d=IntakeDocument(answers=mapOf("reason_now" to IntakeAnswer("טקסט","follow_up")));val b=IntakeContract.body("save","ABCDEFAB-CDEF-4ABC-8DEF-ABCDEFABCDEF",null,d);assertEquals(JsonNull,b["expected_revision"]);assertEquals(JsonPrimitive("abcdefab-cdef-4abc-8def-abcdefabcdef"),b["patient_id"]);assertEquals(d,IntakeContract.json.decodeFromJsonElement<IntakeDocument>(b.getValue("document")))}
 @Test fun appendAndStale(){val d=IntakeDocument(answers=mapOf("reason_now" to IntakeAnswer("מקור","follow_up")));val p=IntakeProposal("reason_now","append","חדש","מקור");val next=d.apply(p,d,p.text);assertEquals("מקור\n\nחדש",next.answer("reason_now").answer);assertEquals("follow_up",next.answer("reason_now").status);assertEquals("מקור",d.answer("reason_now").answer);assertThrows(IntakeFailure::class.java){next.apply(p,d,p.text)}}
 @Test fun fillAndConflict(){val d=IntakeDocument();val p=IntakeProposal("reason_now","fill","חדש","מקור");assertEquals("answered",d.apply(p,d,p.text).answer("reason_now").status);assertThrows(IllegalArgumentException::class.java){d.apply(p.copy(kind="conflict"),d,p.text)};assertThrows(IllegalArgumentException::class.java){d.apply(p.copy(question_id="patient_words"),d,p.text)}}
}
