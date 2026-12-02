package com.cbtipul.app.data

import com.sun.net.httpserver.HttpServer
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.functions.Functions
import io.github.jan.supabase.functions.functions
import io.ktor.client.plugins.timeout
import io.ktor.client.request.setBody
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import java.net.InetSocketAddress
import kotlin.time.Duration.Companion.milliseconds
import io.ktor.client.engine.okhttp.OkHttp
import java.util.concurrent.TimeUnit

class IntakeTransportTest {
 @Test fun sdkErrorCodesSurviveWithoutExposingBodies()=runBlocking {
  var status=400
  var response="""{"error":"invalid_request"}"""
  val server=HttpServer.create(InetSocketAddress("127.0.0.1",0),0)
  server.createContext("/"){e->val bytes=response.toByteArray();e.responseHeaders.add("Content-Type","application/json");e.sendResponseHeaders(status,bytes.size.toLong());e.responseBody.use{it.write(bytes)}}
  server.start()
  val client=createSupabaseClient("http://127.0.0.1:${server.address.port}","synthetic-public"){install(Functions)}
  try {
   for((http,raw,code) in listOf(
    Triple(400,"""{"error":"invalid_request"}""","invalid_request"),
    Triple(409,"""{"error":"saved_summary_required"}""","saved_summary_required"),
    Triple(403,"""{"error":"consent_required"}""","consent_required"),
    Triple(500,"SYNTHETIC_PRIVATE_BODY","failed")
   )){
    status=http;response=raw
    val error=try{IntakeService.callService(client,"suggest-intake-answers",buildJsonObject{});error("expected rejection")}catch(e:IntakeFailure){e}
    assertEquals(code,error.code)
    assertFalse(error.toString().contains("SYNTHETIC_PRIVATE_BODY"))
   }
  }finally{client.close();server.stop(0)}
 }
 @Test fun suggestionsOutlastDefaultTimeoutAndSendOriginalTextWithoutSaving()=runBlocking {
  val requests=java.util.concurrent.CopyOnWriteArrayList<Pair<String,JsonObject>>()
  val server=HttpServer.create(InetSocketAddress("127.0.0.1",0),0)
  server.createContext("/"){e->
   requests+=e.requestURI.path to Json.parseToJsonElement(e.requestBody.bufferedReader().readText()).jsonObject
   Thread.sleep(400)
   val bytes="""{"proposals":[]}""".toByteArray()
   e.responseHeaders.add("Content-Type","application/json")
   runCatching {e.sendResponseHeaders(200,bytes.size.toLong());e.responseBody.use{it.write(bytes)}}
  }
  server.start()
  val client=createSupabaseClient("http://127.0.0.1:${server.address.port}","synthetic-public"){install(Functions);requestTimeout=50.milliseconds;httpEngine=OkHttp.create { config { readTimeout(100,TimeUnit.MILLISECONDS) } }}
  try {
   val body=IntakeContract.suggestionBody("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",IntakeDocument(answers=mapOf("reason_now" to IntakeAnswer("unsaved","follow_up"))))
   // Reproduce the previous fix: a long overall timeout alone still fails
   // against OkHttp's short socket read timeout.
   val previousFailure=runCatching {
    client.functions.invoke("suggest-intake-answers") {
     headers.appendAll(PatientNameSync.jsonHeaders())
     setBody(body.toString())
     timeout { requestTimeoutMillis=120_000 }
    }
   }.exceptionOrNull()
   assertNotNull(previousFailure)
   // Let the first synthetic handler finish before measuring the fixed request.
   kotlinx.coroutines.delay(450)
   requests.clear()
   val response=IntakeService.callService(client,"suggest-intake-answers",body)
   assertEquals(emptyList<IntakeProposal>(),IntakeContract.json.decodeFromString<IntakeSuggestions>(response).proposals)
   assertEquals(1,requests.size)
   assertEquals("/functions/v1/suggest-intake-answers",requests.single().first)
   assertEquals(body,requests.single().second)
   val failure=try{IntakeService.callService(client,"patient-intake",buildJsonObject{put("action","load")});error("expected default timeout")}catch(e:IntakeFailure){e}
   assertEquals("request_timeout",failure.code)
  }finally{client.close();server.stop(0)}
 }
 @Test fun structuredAndBareCodesAreRecognized() {
  assertEquals("invalid_request",IntakeService.errorCode("invalid_request",400))
  assertEquals("revision_conflict",IntakeService.errorCode("""{"error":{"code":"revision_conflict"}}""",409))
  assertEquals("failed",IntakeService.errorCode("private response",500))
 }
}
