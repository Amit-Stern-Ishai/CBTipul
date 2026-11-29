package com.cbtipul.app.data
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
class DownwardArrowTest {
 @Test fun partialStableRetry(){val d=ArrowDocument();assertTrue(d.valid());val first=ArrowContract.body("save","p","stable",null,d);assertEquals(first,ArrowContract.body("save","p","stable",null,d));assertEquals(JsonNull,first["expected_revision"]);assertEquals(JsonNull,first["document"]!!.jsonObject["core_belief"])}
 @Test fun orderAndIndependentQuestions(){val d=ArrowDocument(steps=listOf(ArrowStep("first",""),ArrowStep("second","b")));assertTrue(d.valid());assertEquals(listOf("first","second"),d.steps.map{it.question});assertEquals(d,ArrowContract.json.decodeFromJsonElement<ArrowDocument>(ArrowContract.json.encodeToJsonElement(d)))}
 @Test fun limits(){assertFalse(ArrowDocument(event="x".repeat(10001)).valid());assertFalse(ArrowDocument(core_belief="x".repeat(501)).valid());assertFalse(ArrowDocument(steps=List(51){ArrowStep()}).valid());assertFalse(ArrowDocument(steps=listOf(ArrowStep(" ",""))).valid());assertTrue(ArrowDocument(core_belief="").valid())}
}
