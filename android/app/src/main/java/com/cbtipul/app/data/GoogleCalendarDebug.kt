package com.cbtipul.app.data

import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.functions.functions
import io.ktor.client.statement.bodyAsText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.serialization.json.*

data class GoogleCalendarDebugResult(val url:String?=null,val authorized:Boolean?=null,val status:Int?=null,val code:String?=null)
object GoogleCalendarDebugCodec {
 fun code(body:String):String? = EdgePayload.codeAndMessage(body).first.takeIf { Regex("^[a-zA-Z][a-zA-Z0-9_-]{0,63}$").matches(it) }
 fun decode(body:String,begin:Boolean):GoogleCalendarDebugResult {
  val root=Json.parseToJsonElement(body).jsonObject
  return if(begin){val url=root.getValue("authorization_url").jsonPrimitive.content;val uri=java.net.URI(url);require(uri.scheme=="https"&&!uri.host.isNullOrBlank()&&uri.userInfo==null);GoogleCalendarDebugResult(url=url)}
  else GoogleCalendarDebugResult(authorized=root.getValue("authorized").jsonPrimitive.boolean)
 }
}
class GoogleCalendarDebug(private val client:SupabaseClient) {
 suspend fun request(endpoint:String,action:String):String {
  require((endpoint=="google-calendar-connect" && action=="begin") || (endpoint=="google-calendar-sync" && action in listOf("status","enable","pause")))
  val owner=client.auth.currentUserOrNull()?.id?:throw CancellationException()
  fun checkOwner(){if(client.auth.currentUserOrNull()?.id!=owner || Entitlements.state.value.identity!=owner || Entitlements.state.value.role!=AppRole.Therapist)throw CancellationException()}
  checkOwner()
  val response=client.functions.invoke(endpoint,body=buildJsonObject{put("action",action)},headers=PatientNameSync.jsonHeaders())
  val body=response.bodyAsText();currentCoroutineContext().ensureActive();checkOwner()
  check(response.status.value in 200..299)
  return body
 }
}
