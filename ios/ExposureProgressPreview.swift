#if DEBUG
import SwiftUI
struct ExposureProgressPreview:View {
 let patientMode:Bool
 @State private var data:ExposureProgressState
 @State private var selected:String?;@State private var choosing=false;@State private var form:String?;@State private var undoID:String?;@State private var undoStage:String?;@State private var adding=false;@State private var title=""
 init(patientMode:Bool=false,state:String="practices",stage:String?=nil){self.patientMode=patientMode;_data=State(initialValue:.fixture(state));_selected=State(initialValue:stage)}
 private var stage:ExposureStage?{data.stages.first{$0.id==(selected ?? data.current)}}
 var body:some View {NavigationStack{ScrollView{VStack(alignment:.leading,spacing:24){
 Text("תצוגת בדיקה · נתונים לדוגמה בלבד").font(BrandTypography.footnote).foregroundStyle(Theme.textBody)
 if let s=stage {card(s)}else{VStack(alignment:.leading,spacing:16){Text(selected != nil ? "השלב אינו זמין במדרג" : patientMode ? "עדיין לא הוגדר תרגול חשיפה" : data.stages.isEmpty ? "כאן מתחילים את מדרג החשיפות" : "בחרו שלב להתחיל ממנו").font(BrandTypography.title2);if selected != nil {Button("חזרה לשלב הנוכחי"){selected=nil}};if !patientMode && data.stages.isEmpty {Button("יצירת מדרג חשיפות"){adding=true}.buttonStyle(.borderedProminent).foregroundStyle(.white)}}.padding(20).background(Theme.surface,in:RoundedRectangle(cornerRadius:16))}
 Text("כל שלבי המדרג").font(BrandTypography.title2)
 ForEach(Array(data.stages.enumerated()),id:\.element.id){i,s in Button{selected=s.id} label:{HStack(alignment:.top,spacing:12){Text("\(i+1)").font(BrandTypography.title2);VStack(alignment:.leading,spacing:7){Text(s.item.situation).font(BrandTypography.headline);if s.id==data.current{Text("השלב הנוכחי").font(BrandTypography.caption)};Text("\(s.practices.count) תרגולים · לפני \(s.beforeSubmitted ? "מולא" : s.before != nil ? "טיוטה" : "טרם מולא") · אחרי \(s.afterSubmitted ? "מולא" : s.after != nil ? "טיוטה" : "טרם מולא")").font(BrandTypography.footnote).foregroundStyle(Theme.textBody)};Spacer(minLength:4);Text(s.item.difficulty.map{"\($0)%"} ?? "טרם דורג").font(BrandTypography.caption)}.frame(maxWidth:.infinity,alignment:.leading).padding(16).background(s.id==data.current ? Theme.gold.opacity(0.08) : Theme.surface,in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)}
 }.padding(20)}.background(Theme.base).navigationTitle("תרגולי חשיפה").navigationBarTitleDisplayMode(.inline).toolbar{if !patientMode && !data.stages.isEmpty{ToolbarItem(placement:.primaryAction){Button("בחירת שלב נוכחי"){choosing=true}}}}
 .environment(\.layoutDirection,.rightToLeft).tint(Theme.gold).foregroundStyle(Theme.textBright)
 .confirmationDialog("בחירת שלב נוכחי",isPresented:$choosing,titleVisibility:.visible){ForEach(data.stages){s in Button(s.item.situation){data.select(s.id,therapist:!patientMode);selected=nil}}}
 .alert("מצב חדש במדרג לדוגמה",isPresented:$adding){TextField("המצב",text:$title);Button("שמירה"){guard !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return};data.stages.append(ExposureStage(item:ExposureItem(situation:title),before:nil,after:nil));title="";choosing=true};Button("ביטול",role:.cancel){}}
 .sheet(isPresented:Binding(get:{form != nil},set:{if !$0{form=nil}})){if let s=stage,let part=form {ExposureAttemptsView(patientID:patientMode ? nil : "11111111-1111-4111-8111-111111111111",stagePreview:s.record,stagePart:part,onStageSave:{r in if let i=data.stages.firstIndex(where:{$0.id==s.id}){data.stages[i].before=r.before;data.stages[i].after=r.after};form=nil})}}
 }}
 private func fact(_ label:String,_ value:String)->some View{VStack(alignment:.leading,spacing:6){Text(label).font(BrandTypography.caption).foregroundStyle(Theme.textBody);Text(value).font(BrandTypography.headline)}.frame(maxWidth:.infinity,alignment:.leading)}
 private func card(_ s:ExposureStage)->some View{VStack(alignment:.leading,spacing:20){
 Text("\(s.id==data.current ? "השלב הנוכחי" : "שלב במדרג") · \((data.stages.firstIndex{$0.id==s.id} ?? 0)+1) מתוך \(data.stages.count)").font(BrandTypography.subheadline).foregroundStyle(Theme.gold).accessibilityIdentifier("stage-heading")
 Text(s.item.situation).font(BrandTypography.title2).fixedSize(horizontal:false,vertical:true)
 Text("רמת קושי · \(s.item.difficulty.map{"\($0)%"} ?? "טרם דורג")").font(BrandTypography.subheadline).foregroundStyle(Theme.textBody)
 Divider();HStack(alignment:.top){fact("לפני החשיפה",s.beforeSubmitted ? "מולא" : s.before == nil ? "טרם מולא" : "טיוטה");fact("תרגולים","\(s.practices.count)");fact("אחרי החשיפה",s.afterSubmitted ? "מולא" : s.after == nil ? "טרם מולא" : "טיוטה")};Divider()
 if !s.beforeSubmitted{Button("מילוי לפני החשיפה"){form="before"}.buttonStyle(.borderedProminent).foregroundStyle(.white)}else{Button("סימון תרגול נוסף"){let id=UUID().uuidString;data.log(stage:s.id,id:id,date:Date());undoID=id;undoStage=s.id}.buttonStyle(.borderedProminent).foregroundStyle(.white).disabled(patientMode && s.id != data.current);Button("עריכת לפני החשיפה"){form="before"}}
 if !s.practices.isEmpty || s.after != nil{Button(s.after == nil ? "מילוי אחרי החשיפה" : "עריכת אחרי החשיפה"){form="after"}}
 if s.before != nil && !s.beforeSubmitted{Button("סיום מילוי לפני החשיפה"){if let i=data.stages.firstIndex(where:{$0.id==s.id}){data.stages[i].beforeSubmitted=true}}}
 if s.after != nil && !s.afterSubmitted{Button("סיום מילוי אחרי החשיפה"){if let i=data.stages.firstIndex(where:{$0.id==s.id}){data.stages[i].afterSubmitted=true}}}
 if let id=undoID,undoStage==s.id{HStack{Text("התרגול נוסף בתצוגת הבדיקה").font(BrandTypography.footnote);Button("ביטול"){data.undo(stage:s.id,id:id);undoID=nil}}}
 if !s.practices.isEmpty{DisclosureGroup("מועדי התרגול"){ForEach(s.practices){p in Text(p.practicedAt,style:.date).font(BrandTypography.body)}}}
 if selected != nil && s.id != data.current{Button("חזרה לשלב הנוכחי"){selected=nil}}
 }.frame(maxWidth:.infinity,alignment:.leading).padding(22).background(Theme.surface,in:RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).stroke(s.id==data.current ? Theme.gold : Theme.borderFaint,lineWidth:2))}
}
#endif
