import Foundation
struct ExposurePracticeLog: Identifiable, Equatable { var id:String; var practicedAt:Date }
struct ExposureStage: Identifiable {
 var item:ExposureItem
 var id:String { item.id.uuidString.lowercased() }
 var before:PracticeBefore?; var after:PracticeAfter?
 var beforeSubmitted=false; var afterSubmitted=false
 var practices:[ExposurePracticeLog]=[]
 var record:PracticeRecord { PracticeRecord(id:id,patient_id:"11111111-1111-4111-8111-111111111111",created_at:"2026-11-30",updated_at:"2026-11-30",situation:PracticeSituation(text:item.situation,hierarchy_item_id:id),before:before,after:after,situation_revision:"fixture",before_revision:before == nil ? nil : "fixture",after_revision:after == nil ? nil : "fixture") }
}
struct ExposureProgressState {
 var stages:[ExposureStage]; var current:String?
 mutating func log(stage:String,id:String,date:Date) { guard let i=stages.firstIndex(where:{$0.id==stage}),!stages[i].practices.contains(where:{$0.id==id}) else{return};stages[i].practices.append(.init(id:id,practicedAt:date)) }
 mutating func undo(stage:String,id:String) { guard let i=stages.firstIndex(where:{$0.id==stage}) else{return};stages[i].practices.removeAll{$0.id==id} }
 mutating func select(_ id:String,therapist:Bool) { guard therapist,stages.contains(where:{$0.id==id}) else{return};current=id }
 static func fixture(_ state:String="practices")->Self {
 let titles=["לשאול שאלה קצרה בהודעה","לשאול שאלה בקבוצה קטנה","לפתוח שיחה עם אדם חדש","להציג רעיון בפני הקבוצה","להוביל דיון קצר"]
 var s=titles.enumerated().map { i,t in ExposureStage(item:ExposureItem(id:UUID(uuidString:"00000000-0000-4000-8000-00000000000\(i+1)")!,situation:t,difficulty:[20,45,0,nil,75][i]),before:nil,after:nil) }
 if state=="empty"{return Self(stages:[],current:nil)}
 s[0].before=PracticeBefore(behavioral_goal:"לשאול שאלה אחת");s[0].beforeSubmitted=true;s[0].practices=[.init(id:"earlier",practicedAt:Date(timeIntervalSince1970:1795600800))]
 if state != "new" {s[1].before=PracticeBefore(automatic_thoughts:["אולי לא יבינו את השאלה שלי"],rational_response:"אפשר לנסח שוב",behavioral_goal:"לשאול שאלה אחת ולתת לעצמי זמן");s[1].beforeSubmitted=true}
 if ["practices","after"].contains(state){s[1].practices=(1...3).map{.init(id:"practice-\($0)",practicedAt:Date(timeIntervalSince1970:1795687200+Double($0)*86400))}}
 if state=="after"{s[1].after=PracticeAfter(lessons_learned:"יכולתי לשאול גם כשהרגשתי חשש");s[1].afterSubmitted=true}
 return Self(stages:s,current:state=="none" ? nil : s[1].id)
 }
}
