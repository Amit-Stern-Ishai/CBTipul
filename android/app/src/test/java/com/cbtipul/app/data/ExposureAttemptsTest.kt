package com.cbtipul.app.data
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
class ExposureAttemptsTest {
 @Test fun identityAndStableRetry(){val d=PracticeContract.json.encodeToJsonElement(PracticeSituation());val b=PracticeContract.body("save_situation",null,"same",document=d);assertFalse(b.containsKey("patient_id"));assertEquals(b,PracticeContract.body("save_situation",null,"same",document=d));assertEquals(JsonPrimitive("selected"),PracticeContract.body("list","selected")["patient_id"])}
 @Test fun independentPartAndZero(){val d=PracticeContract.json.encodeToJsonElement(PracticeBefore(feelings=listOf(DiaryFeeling("חשש",0))));val b=PracticeContract.body("save_before",null,"same",document=d);assertEquals(JsonNull,b["expected_revision"]);assertEquals(JsonNull,d.jsonObject["date"]);assertEquals(0,d.jsonObject["feelings"]!!.jsonArray[0].jsonObject["intensity"]!!.jsonPrimitive.int);assertFalse(d.jsonObject.containsKey("situation"));assertFalse(d.jsonObject.containsKey("after"))}
 @Test fun listWithoutForms(){val p=PracticeContract.json.decodeFromString<PracticePage>("""{"attempts":[{"id":"a","patient_id":"p","created_at":"t","updated_at":"t","situation":{"text":"snapshot","hierarchy_item_id":null},"situation_revision":"s","before_revision":null,"after_revision":null}],"next_cursor":{"id":"a","created_at":"t"}}""");assertNull(p.attempts[0].before);assertEquals("a",p.next_cursor?.id)}
}
