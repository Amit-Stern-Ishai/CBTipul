package com.cbtipul.app.data
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.functions.functions
import io.ktor.client.statement.bodyAsText
import io.ktor.client.plugins.timeout
import io.ktor.client.plugins.HttpRequestTimeoutException
import io.ktor.client.request.setBody
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

val intakeStatuses=linkedMapOf("unanswered" to "טרם נענה","answered" to "נענה","follow_up" to "לחזור לזה","not_applicable" to "לא רלוונטי")
@Serializable data class IntakeAnswer(val answer:String="",val status:String="unanswered")
@Serializable data class IntakeDocument(val template_version:Int=1,val answers:Map<String,IntakeAnswer> = emptyMap()) {
 fun unanswered()=intakeQuestions.filter{answer(it.id).status!="not_applicable"&&answer(it.id).answer.isBlank()}
 fun answer(id:String)=answers[id]?:IntakeAnswer()
 fun valid()=template_version==1&&answers.size<=100&&answers.all{it.value.answer.length<=10000&&it.value.status in intakeStatuses}
 fun apply(p:IntakeProposal,snapshot:IntakeDocument,text:String):IntakeDocument {
  val current=answer(p.question_id)
  if(current!=snapshot.answer(p.question_id))throw IntakeFailure("field_changed")
  require(intakeQuestions.any{it.id==p.question_id&&!it.manual}&&p.kind!="conflict"&&current.status!="not_applicable"&&(p.kind!="fill"||current.answer.isBlank())&&text.isNotBlank())
  val result=if(p.kind=="append"&&current.answer.isNotEmpty())current.answer+"\n\n"+text.trim() else text.trim()
  if(result.length>10000)throw IntakeFailure("input_too_large")
  return copy(answers=answers+(p.question_id to IntakeAnswer(result,if(current.status=="follow_up")"follow_up" else "answered")))
 }
}
@Serializable data class IntakeRecord(val patient_id:String,val document:IntakeDocument?,val revision:String?,val created_at:String?=null,val updated_at:String?=null)
@Serializable data class IntakeProposal(val question_id:String,val kind:String,val text:String,val excerpt:String)
@Serializable data class IntakeSuggestions(val proposals:List<IntakeProposal>)
class IntakeFailure(val code:String):Exception() { val label:String get()=when(code){"saved_summaries_required"->"כדי לקבל הצעות, יש לשמור לפחות סיכום מפגש אחד.";"request_timeout"->"קבלת ההצעות נמשכה זמן רב מדי. הטקסט נשאר כאן. אפשר לנסות שוב.";"invalid_request","invalid_document"->"שירות ההצעות לא קיבל את הבקשה. אפשר לנסות שוב; אם הבעיה נמשכת, יש לפנות לתמיכה.";"consent_required"->"נדרש אישור שיתוף מידע עם AI. נסו שוב כדי לבדוק את האישור.";"unauthorized"->"לא ניתן לאמת את ההתחברות כרגע. נסו שוב.";"invalid_ai_response"->"התקבלה תשובה לא תקינה משירות ההצעות. אפשר לנסות שוב.";"revision_conflict"->"האינטייק השתנה במכשיר אחר. השינויים שלכם נשארו כאן.";"saved_summary_required"->"שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";"summary_text_required"->"שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";"session_required"->"שירות ההצעות עדיין אינו תומך בסיכומי המפגשים. אפשר להמשיך למלא ידנית.";"field_changed"->"התשובה השתנתה מאז הבקשה. עיינו בה שוב ובקשו הצעות מחדש.";"input_too_large"->"הטקסט ארוך מדי. יש לקצר ולנסות שוב.";"ai_allowance_or_rate_limit"->"לא ניתן לקבל הצעות כרגע בגלל מגבלת שימוש. אפשר להמשיך ידנית ולנסות בהמשך.";"access_denied","ai_access_denied"->"אין כרגע הרשאה לפעולה זו.";else->"הפעולה לא הושלמה. השינויים נשארו כאן. אפשר לנסות שוב."} }
object IntakeContract {
 fun suggestionBody(patient:String,document:IntakeDocument):JsonObject {
  require(document.valid())
  return buildJsonObject{put("patient_id",patient.lowercase());put("document",json.encodeToJsonElement(document))}
 }

 val json=Json{ignoreUnknownKeys=true;encodeDefaults=true;explicitNulls=true}
 fun body(action:String,patient:String,revision:String?,document:IntakeDocument)=buildJsonObject{require(document.valid());put("action",action);put("patient_id",patient.lowercase());if(action=="save"){put("expected_revision",revision?.let(::JsonPrimitive)?:JsonNull);put("document",json.encodeToJsonElement(document))}}
}
class IntakeService(private val client:SupabaseClient,private val consent:AiConsentStore){
 companion object {
  private val safeCodes=setOf("saved_summaries_required","invalid_request","invalid_document","input_too_large","session_not_found","session_unavailable","saved_summary_required","summary_text_required","consent_required","consent_unavailable","unauthorized","access_denied","ai_access_denied","ai_allowance_or_rate_limit","ai_unavailable","invalid_ai_response","service_unavailable","revision_conflict")
  internal fun errorCode(raw:String,status:Int?):String {
   val parsed=EdgePayload.codeAndMessage(raw).first
   return listOf(parsed,raw.trim()).firstOrNull{it in safeCodes} ?: when(status){401->"unauthorized";403->"access_denied";413->"input_too_large";429->"ai_allowance_or_rate_limit";else->"failed"}
  }
  internal suspend fun callService(client:SupabaseClient,endpoint:String,body:JsonObject):String {
   try {
    val response=client.functions.invoke(endpoint) {
     headers.appendAll(PatientNameSync.jsonHeaders())
     setBody(IntakeContract.json.encodeToString(JsonObject.serializer(),body))
     // AI generation can take longer than the SDK's 10-second default.
     // Keep normal intake loads/saves on their existing timeout.
     if(endpoint=="suggest-intake-answers") timeout { requestTimeoutMillis=120_000; socketTimeoutMillis=120_000 }
    }
    diagnostic(response.status.value,"success")
    return response.bodyAsText()
   } catch(e:CancellationException){throw e}
   catch(e:Exception){
    val status=EdgePayload.httpStatus(e)
    val code=if(e is HttpRequestTimeoutException) "request_timeout" else errorCode(EdgePayload.responseBody(e),status)
    diagnostic(status,code)
    throw IntakeFailure(code)
   }
  }
  private fun diagnostic(status:Int?,code:String) {
   if(com.cbtipul.app.BuildConfig.DEBUG) runCatching {
    android.util.Log.i("IntakeTransport","http=${status ?: 0} outcome=$code")
   }
  }
 }
 private suspend inline fun <reified T> invoke(endpoint:String,body:JsonObject):T {
  val owner=client.auth.currentUserOrNull()?.id?:throw IntakeFailure("access_denied")
  if(Entitlements.state.value.role!=AppRole.Therapist)throw IntakeFailure("access_denied")
  try{val raw=callService(client,endpoint,body);currentCoroutineContext().ensureActive();if(owner!=client.auth.currentUserOrNull()?.id)throw CancellationException();return IntakeContract.json.decodeFromString<T>(raw)}
  catch(e:CancellationException){throw e}catch(e:IntakeFailure){throw e}catch(e:Exception){throw IntakeFailure("invalid_ai_response")}
 }
 suspend fun loadSave(action:String,patient:String,revision:String?,document:IntakeDocument):IntakeRecord {val owner=client.auth.currentUserOrNull()?.id;if(action=="save")Entitlements.requireWrite();currentCoroutineContext().ensureActive();if(owner==null||owner!=client.auth.currentUserOrNull()?.id)throw CancellationException();val r=invoke<IntakeRecord>("patient-intake",IntakeContract.body(action,patient,revision,document));require(r.patient_id.equals(patient,true)&&(r.document==null||(r.document.valid()&&!r.revision.isNullOrEmpty())));return r}
 suspend fun suggestions(patient:String,document:IntakeDocument,isCurrent:()->Boolean):List<IntakeProposal>{val payload=IntakeContract.suggestionBody(patient,document);consent.ensureGranted();if(!isCurrent())throw CancellationException();Entitlements.requireWrite();if(!isCurrent())throw CancellationException();val r=invoke<IntakeSuggestions>("suggest-intake-answers",payload);require(r.proposals.size<=28&&r.proposals.map{it.question_id}.distinct().size==r.proposals.size&&r.proposals.all{p->intakeQuestions.any{it.id==p.question_id&&!it.manual}&&p.kind in listOf("fill","append","conflict")&&p.text.isNotBlank()&&p.text.length<=1500&&p.excerpt.isNotBlank()&&p.excerpt.length<=500});return r.proposals}
}
