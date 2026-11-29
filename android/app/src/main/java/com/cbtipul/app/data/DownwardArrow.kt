package com.cbtipul.app.data

import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.functions.functions
import io.ktor.client.statement.bodyAsText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

@Serializable data class ArrowStep(val question:String="ומה המשמעות של זה לגביך?",val answer:String="")
@Serializable data class ArrowDocument(val event:String="",val steps:List<ArrowStep> = listOf(ArrowStep()),val core_belief:String?=null) {
    fun valid():Boolean=event.codePointCount(0,event.length)<=10000&&steps.size<=50&&steps.all { it.question.isNotBlank()&&it.question.codePointCount(0,it.question.length)<=1000&&it.answer.codePointCount(0,it.answer.length)<=3000 }&&(core_belief?.let{it.codePointCount(0,it.length)}?:0)<=500
}
@Serializable data class ArrowMetadata(val id:String,val created_at:String)
@Serializable data class ArrowRecord(val id:String,val patient_id:String,val revision:String,val created_at:String,val updated_at:String,val document:ArrowDocument)
object ArrowContract {
    val json=Json { ignoreUnknownKeys=true;encodeDefaults=true;explicitNulls=true }
    fun body(action:String,patient:String,id:String?=null,revision:String?=null,document:ArrowDocument?=null)=buildJsonObject {
        require(action in setOf("list","load","save"));put("action",action);put("patient_id",patient)
        if(action!="list"){require(!id.isNullOrEmpty());put("id",id)}
        if(action=="save"){require(document!=null&&document.valid());put("expected_revision",revision?.let(::JsonPrimitive)?:JsonNull);put("document",json.encodeToJsonElement(document))}
    }
}
class DownwardArrowService(private val client:SupabaseClient) {
    private suspend fun invoke(body:JsonObject):JsonObject {
        val owner=client.auth.currentUserOrNull()?.id?:throw ConceptFailure(ConceptFailure.Kind.Access)
        if(body["action"]?.jsonPrimitive?.content=="save")Entitlements.requireWrite()
        try {
            val response=client.functions.invoke("patient-downward-arrow",body=body,headers=PatientNameSync.jsonHeaders())
            currentCoroutineContext().ensureActive();if(owner!=client.auth.currentUserOrNull()?.id)throw CancellationException()
            return ArrowContract.json.parseToJsonElement(response.bodyAsText()).jsonObject
        }catch(e:CancellationException){throw e}catch(e:Exception){val status=EdgePayload.httpStatus(e);throw ConceptFailure(when(status){409->ConceptFailure.Kind.Conflict;401,403->ConceptFailure.Kind.Access;else->ConceptFailure.Kind.Failed})}
    }
    suspend fun list(patient:String):List<ArrowMetadata> {
        val rows=invoke(ArrowContract.body("list",patient))["worksheets"]?:error("invalid_response")
        return ArrowContract.json.decodeFromJsonElement<List<ArrowMetadata>>(rows).sortedByDescending { it.created_at }
    }
    suspend fun record(action:String,patient:String,id:String,revision:String?=null,document:ArrowDocument?=null):ArrowRecord {
        val value=ArrowContract.json.decodeFromJsonElement<ArrowRecord>(invoke(ArrowContract.body(action,patient,id,revision,document)))
        require(value.id.equals(id,true)&&value.patient_id.equals(patient,true)&&value.revision.isNotEmpty()&&value.document.valid());return value
    }
}
