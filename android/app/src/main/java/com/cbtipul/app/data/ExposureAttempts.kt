package com.cbtipul.app.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
@Serializable data class PracticeSituation(
 val text: String = "",
 val hierarchy_item_id: String? = null,
)
@Serializable data class PracticeBefore(
 val date: String? = null,
 val automatic_thoughts: List<String> = emptyList(),
 val feelings: List<DiaryFeeling> = emptyList(),
 val thinking_errors: List<String> = emptyList(),
 val alternative_thoughts: List<String> = emptyList(),
 val rational_response: String = "",
 val behavioral_goal: String = "",
)
@Serializable data class PracticeAfter(
 val date: String? = null,
 val goals_achieved: String = "",
 val predictions_observed: String = "",
 val reframing_help: String = "",
 val unexpected_thoughts_and_response: String = "",
 val lessons_learned: String = "",
)
@Serializable data class PracticeOption(val id:String,val situation:String)
@Serializable data class PracticeCursor(val id:String,val created_at:String)
@Serializable data class PracticeRecord(val id:String,val patient_id:String,val created_at:String,val updated_at:String,val situation:PracticeSituation,val before:PracticeBefore?=null,val after:PracticeAfter?=null,val situation_revision:String,val before_revision:String?=null,val after_revision:String?=null)
@Serializable data class PracticePage(val attempts:List<PracticeRecord>,val next_cursor:PracticeCursor?=null)
@Serializable data class PracticeOptions(val items:List<PracticeOption>)
object PracticeContract {
 val json=Json{ignoreUnknownKeys=true;encodeDefaults=true;explicitNulls=true}
 fun body(action:String,patient:String?,id:String?=null,revision:String?=null,document:JsonElement?=null,cursor:PracticeCursor?=null)=buildJsonObject {
 put("action",action);if(patient!=null)put("patient_id",patient);if(id!=null)put("attempt_id",id)
 if(action.startsWith("save_")){put("expected_revision",revision?.let(::JsonPrimitive)?:JsonNull);put("document",document?:JsonNull)}
 if(cursor!=null)put("cursor",json.encodeToJsonElement(cursor))
 }
}
