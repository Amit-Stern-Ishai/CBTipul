package com.cbtipul.app.data
import java.util.UUID

data class ExposurePracticeLog(val id:String,val practicedAt:String)
data class ExposureStage(val item:ExposureItem,val before:PracticeBefore?=null,val after:PracticeAfter?=null,val beforeSubmitted:Boolean=false,val afterSubmitted:Boolean=false,val practices:List<ExposurePracticeLog> = emptyList()){
 val id get()=item.id
 fun record()=PracticeRecord(id,"11111111-1111-4111-8111-111111111111","2026-11-30","2026-11-30",PracticeSituation(item.situation,id),before,after,"fixture",if(before==null)null else "fixture",if(after==null)null else "fixture")
}
data class ExposureProgress(val stages:List<ExposureStage>,val current:String?){
 fun log(stage:String,id:String,date:String)=copy(stages=stages.map{if(it.id!=stage||it.practices.any{p->p.id==id})it else it.copy(practices=it.practices+ExposurePracticeLog(id,date))})
 fun undo(stage:String,id:String)=copy(stages=stages.map{if(it.id!=stage)it else it.copy(practices=it.practices.filter{p->p.id!=id})})
 fun select(id:String,therapist:Boolean)=if(therapist&&stages.any{it.id==id})copy(current=id) else this
 companion object{fun fixture(state:String="practices"):ExposureProgress{
 if(state=="empty")return ExposureProgress(emptyList(),null)
 val titles=listOf("לשאול שאלה קצרה בהודעה","לשאול שאלה בקבוצה קטנה","לפתוח שיחה עם אדם חדש","להציג רעיון בפני הקבוצה","להוביל דיון קצר")
 val stages=titles.mapIndexed{i,t->ExposureStage(ExposureItem("00000000-0000-4000-8000-00000000000${i+1}",t,listOf(20,45,0,null,75)[i]))}.toMutableList()
 stages[0]=stages[0].copy(before=PracticeBefore(behavioral_goal="לשאול שאלה אחת"),beforeSubmitted=true,practices=listOf(ExposurePracticeLog("earlier","2026-11-25")))
 if(state!="new")stages[1]=stages[1].copy(before=PracticeBefore(automatic_thoughts=listOf("אולי לא יבינו את השאלה שלי"),rational_response="אפשר לנסח שוב",behavioral_goal="לשאול שאלה אחת ולתת לעצמי זמן"),beforeSubmitted=true)
 if(state in listOf("practices","after"))stages[1]=stages[1].copy(practices=(1..3).map{ExposurePracticeLog("practice-$it","2026-11-${26+it}")})
 if(state=="after")stages[1]=stages[1].copy(after=PracticeAfter(lessons_learned="יכולתי לשאול גם כשהרגשתי חשש"),afterSubmitted=true)
 return ExposureProgress(stages,if(state=="none")null else stages[1].id)
 }}
}
