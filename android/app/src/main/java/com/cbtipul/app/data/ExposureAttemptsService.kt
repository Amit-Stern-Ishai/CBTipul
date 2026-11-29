package com.cbtipul.app.data
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.functions.functions
import io.ktor.client.statement.bodyAsText
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.*
class PracticeFailure(val code:String):Exception()
class PracticeService(private val client:SupabaseClient){
 suspend fun call(body:JsonObject):String {val owner=client.auth.currentUserOrNull()?.id?:throw PracticeFailure("access");try{val r=client.functions.invoke("patient-exposure-attempts",body=body,headers=PatientNameSync.jsonHeaders());val text=r.bodyAsText();if(owner!=client.auth.currentUserOrNull()?.id)throw CancellationException();return text}catch(e:CancellationException){throw e}catch(e:Exception){val status=EdgePayload.httpStatus(e);val code=EdgePayload.codeAndMessage(EdgePayload.responseBody(e)).first;throw PracticeFailure(if(code in listOf("revision_conflict","hierarchy_changed"))code!! else if(status==401||status==403)"access" else "failed")}}
 suspend fun list(patient:String?):List<PracticeRecord>{var cursor:PracticeCursor?=null;val rows=mutableListOf<PracticeRecord>();val seen=mutableSetOf<PracticeCursor>();do{val page=PracticeContract.json.decodeFromString<PracticePage>(call(PracticeContract.body("list",patient,cursor=cursor)));rows.addAll(page.attempts);cursor=page.next_cursor;if(cursor!=null&&!seen.add(cursor))throw PracticeFailure("failed")}while(cursor!=null);return rows.sortedByDescending{it.created_at}}
 suspend fun record(patient:String?,id:String,action:String="load",revision:String?=null,document:JsonElement?=null):PracticeRecord{val r=PracticeContract.json.decodeFromString<PracticeRecord>(call(PracticeContract.body(action,patient,id,revision,document)));if(!r.id.equals(id,true)||(patient!=null&&!r.patient_id.equals(patient,true)))throw PracticeFailure("failed");return r}
 suspend fun options(patient:String?)=PracticeContract.json.decodeFromString<PracticeOptions>(call(PracticeContract.body("hierarchy_options",patient))).items
}
