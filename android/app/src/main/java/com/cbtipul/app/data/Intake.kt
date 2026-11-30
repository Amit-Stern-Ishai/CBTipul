package com.cbtipul.app.data
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.functions.functions
import io.ktor.client.statement.bodyAsText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

val intakeStatuses=linkedMapOf("unanswered" to "טרם נענה","answered" to "נענה","follow_up" to "לחזור לזה","not_applicable" to "לא רלוונטי")
@Serializable data class IntakeAnswer(val answer:String="",val status:String="unanswered")
@Serializable data class IntakeDocument(val template_version:Int=1,val answers:Map<String,IntakeAnswer> = emptyMap()) {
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
class IntakeFailure(val code:String):Exception() { val label:String get()=when(code){"revision_conflict"->"האינטייק השתנה במכשיר אחר. השינויים שלכם נשארו כאן.";"saved_summary_required"->"יש לשמור תחילה את סיכום ה־AI של המפגש.";"field_changed"->"התשובה השתנתה מאז הבקשה. עיינו בה שוב ובקשו הצעות מחדש.";"input_too_large"->"הטקסט ארוך מדי. יש לקצר ולנסות שוב.";"ai_allowance_or_rate_limit"->"לא ניתן לקבל הצעות כרגע בגלל מגבלת שימוש. אפשר להמשיך ידנית ולנסות בהמשך.";"access_denied","ai_access_denied"->"אין כרגע הרשאה לפעולה זו.";else->"הפעולה לא הושלמה. השינויים נשארו כאן. אפשר לנסות שוב."} }
object IntakeContract {
 val json=Json{ignoreUnknownKeys=true;encodeDefaults=true;explicitNulls=true}
 fun body(action:String,patient:String,revision:String?,document:IntakeDocument)=buildJsonObject{require(document.valid());put("action",action);put("patient_id",patient.lowercase());if(action=="save"){put("expected_revision",revision?.let(::JsonPrimitive)?:JsonNull);put("document",json.encodeToJsonElement(document))}}
}
class IntakeService(private val client:SupabaseClient,private val consent:AiConsentStore){
 private suspend inline fun <reified T> invoke(endpoint:String,body:JsonObject):T {
  val owner=client.auth.currentUserOrNull()?.id?:throw IntakeFailure("access_denied")
  if(Entitlements.state.value.role!=AppRole.Therapist)throw IntakeFailure("access_denied")
  try{val response=client.functions.invoke(endpoint,body=body,headers=PatientNameSync.jsonHeaders());currentCoroutineContext().ensureActive();if(owner!=client.auth.currentUserOrNull()?.id)throw CancellationException();return IntakeContract.json.decodeFromString<T>(response.bodyAsText())}
  catch(e:CancellationException){throw e}catch(e:Exception){throw IntakeFailure(EdgePayload.codeAndMessage(EdgePayload.responseBody(e)).first?:"failed")}
 }
 suspend fun loadSave(action:String,patient:String,revision:String?,document:IntakeDocument):IntakeRecord {val owner=client.auth.currentUserOrNull()?.id;if(action=="save")Entitlements.requireWrite();currentCoroutineContext().ensureActive();if(owner==null||owner!=client.auth.currentUserOrNull()?.id)throw CancellationException();val r=invoke<IntakeRecord>("patient-intake",IntakeContract.body(action,patient,revision,document));require(r.patient_id.equals(patient,true)&&(r.document==null||(r.document.valid()&&!r.revision.isNullOrEmpty())));return r}
 suspend fun suggestions(patient:String,session:String,document:IntakeDocument,isCurrent:()->Boolean):List<IntakeProposal>{consent.ensureGranted();if(!isCurrent())throw CancellationException();Entitlements.requireWrite();if(!isCurrent())throw CancellationException();val r=invoke<IntakeSuggestions>("suggest-intake-answers",buildJsonObject{put("patient_id",patient.lowercase());put("session_id",session.lowercase());put("document",IntakeContract.json.encodeToJsonElement(document))});require(r.proposals.size<=28&&r.proposals.map{it.question_id}.distinct().size==r.proposals.size&&r.proposals.all{p->intakeQuestions.any{it.id==p.question_id&&!it.manual}&&p.kind in listOf("fill","append","conflict")&&p.text.isNotBlank()&&p.text.length<=1500&&p.excerpt.isNotBlank()&&p.excerpt.length<=500});return r.proposals}
}
