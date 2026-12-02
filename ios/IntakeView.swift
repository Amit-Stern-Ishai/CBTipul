import SwiftUI

struct IntakeView: View {
 let patientID:String; var hasSavedSummaries:Bool? = nil; let onDirty:(Bool)->Void; var onBusy:(Bool)->Void = {_ in}
 @FocusState private var focusedQuestion:String?
 @Environment(AuthManager.self) private var auth
 @State private var draft = IntakeDocument(); @State private var record:IntakeRecord?
 @State private var loaded = false; @State private var busy = false; @State private var error:String?; @State private var message:String?
 @State private var section = intakeQuestions[0].section; @State private var openOnly = false
 @State private var proposals:[IntakeProposal] = []; @State private var snapshot = IntakeDocument(); @State private var aiDone = false
 @State private var operation = "load"; @State private var review = false; @State private var reviewIDs:Set<String> = []
 @State private var conflict = false; @State private var reloadConfirmation = false; @State private var generation = UUID()
 private var dirty:Bool { loaded && draft != (record?.document ?? IntakeDocument()) }
 private var context:String { "\(auth.currentUserId ?? "")|\(patientID)" }
 private var sections:[String] { intakeQuestions.reduce(into:[]) { if !$0.contains($1.section) { $0.append($1.section) } } }
 var body:some View {
  Group {
   VStack(alignment:.leading,spacing:16) {
    HStack {
     Text(dirty ? "שינויים שלא נשמרו" : record?.revision != nil ? "האינטייק מעודכן" : "אפשר לשמור גם חלק מהתשובות").font(BrandTypography.footnote).foregroundStyle(Theme.textBody)
     Spacer()
     Button(busy && operation == "save" ? "שומר…" : "שמירת אינטייק") { Task { await run("save") } }.buttonStyle(.borderedProminent).disabled(!loaded || busy || conflict || !EntitlementState.shared.canWrite)
    }
    if let error {
     Text(error).foregroundStyle(Theme.error)
     Button(conflict ? "טעינת הגרסה העדכנית" : "ניסיון נוסף") {
      if conflict { if dirty { reloadConfirmation = true } else { Task { await run("load") } } }
      else if operation == "suggest" { Task { await suggest() } }
      else { Task { await run(operation) } }
     }.disabled(busy)
    }
    if let message { Text(message).foregroundStyle(message == "האינטייק נשמר" ? Theme.success : Theme.textBody) }
    Button { Task { await suggest() } } label: {
     HStack { if busy && operation == "suggest" { ProgressView() }; Text(busy && operation == "suggest" ? "מחפש הצעות בסיכומי המפגשים…" : "הציעו תשובות מסיכומי המפגשים").frame(maxWidth:.infinity) }
    }.buttonStyle(.bordered)
     .foregroundStyle(hasSavedSummaries == false ? Theme.textBody : Theme.gold)
     .accessibilityHint(hasSavedSummaries == false ? IntakeFailure.history.message : "")
     .disabled(busy || !EntitlementState.shared.canWrite)
    if busy { Text(operation == "suggest" ? "אפשר יהיה לבדוק כל הצעה לפני הוספתה." : operation == "load" ? "טוען את האינטייק…" : "שומר…").font(BrandTypography.footnote).foregroundStyle(Theme.textBody) }
    if loaded {
     ScrollView(.horizontal,showsIndicators:false) {
      HStack(spacing:8) {
       filterButton("לפי נושא",selected:!openOnly && !review){openOnly=false;review=false}
       filterButton("נושאים פתוחים",selected:openOnly){openOnly=true;review=false}
       if aiDone && !reviewIDs.isEmpty { filterButton("הצעות (\(proposals.count))",selected:review){review=true;openOnly=false} }
      }
     }
     if !openOnly && !review {
      Picker("נושא",selection:$section) { ForEach(sections,id:\.self) { name in
       let count=proposals.filter { p in intakeQuestions.contains { $0.id == p.id && $0.section == name } }.count
       Text(count > 0 ? "\(name) · \(count) הצעות לבדיקה" : name).tag(name)
      }}.pickerStyle(.menu)
     }
     if review && !proposals.isEmpty && message == nil { Text("בדקו והוסיפו לתשובות. לאחר הבדיקה, לחצו על שמירת אינטייק.").font(BrandTypography.footnote).foregroundStyle(Theme.textBody) }
     if aiDone && proposals.isEmpty { Text("אין הצעות נוספות לבדיקה").foregroundStyle(Theme.textBody) }
     ForEach(intakeQuestions.filter { review ? reviewIDs.contains($0.id) : openOnly ? ["unanswered","follow_up"].contains(draft.answer($0.id).status) : $0.section == section }) { q in
      VStack(alignment:.leading,spacing:12) {
       Text(q.label).font(BrandTypography.headline)
       TextField("תשובה",text:Binding(get:{draft.answer(q.id).answer},set:{ value in var a=draft.answer(q.id);a.answer=value;draft.answers[q.id]=a;message=nil }),axis:.vertical).lineLimit(2...12).accessibilityLabel(q.label).focused($focusedQuestion,equals:q.id).padding(12).background(Theme.surface).overlay(RoundedRectangle(cornerRadius:10).stroke(Theme.borderFaint)).disabled(busy || !EntitlementState.shared.canWrite)
       Picker("מצב",selection:Binding(get:{draft.answer(q.id).status},set:{ var a=draft.answer(q.id);a.status=$0;draft.answers[q.id]=a;message=nil })) { ForEach(Array(intakeStatuses.enumerated()),id:\.element) { i,s in Text(intakeStatusLabels[i]).tag(s) } }.disabled(busy || !EntitlementState.shared.canWrite)
       ForEach(proposals.filter{$0.id == q.id}) { p in IntakeProposalView(proposal:p,disabled:busy || !EntitlementState.shared.canWrite,skip:{proposals.removeAll{$0.id == p.id}}) { text in do { try draft.apply(p,snapshot:snapshot,text:text);proposals.removeAll{$0.id == p.id};message="ההצעה נוספה לתשובה. יש לשמור את האינטייק." } catch { self.error=(error as? IntakeFailure)?.message ?? IntakeFailure.failed.message } } }
       Divider()
      }.padding(.vertical,8)
     }

    }
    if loaded {
     Divider()
     Text("שאלות שטרם נענו").font(BrandTypography.headline)
     if draft.unanswered.isEmpty { Text("כל השאלות הרלוונטיות נענו.").foregroundStyle(Theme.textBody) }
     ForEach(draft.unanswered) { q in
      Button(q.label) {
       section=q.section;openOnly=false;review=false
       Task { await Task.yield();focusedQuestion=q.id }
      }.frame(maxWidth:.infinity,alignment:.leading)
     }
    }
   }.padding(.vertical,12)
  }
  .task(id:context) { loaded=false;draft=IntakeDocument();record=nil;generation=UUID();proposals=[];aiDone=false;review=false;reviewIDs=[];busy=false;await run("load") }
  .onChange(of:busy) { _,value in onBusy(value) }
  .onChange(of:dirty) { _,value in onDirty(value) }
  .onDisappear { generation=UUID() }
  .alert("לטעון את הגרסה השמורה?",isPresented:$reloadConfirmation) { Button("ביטול",role:.cancel){};Button("טעינה מחדש",role:.destructive){Task{await run("load")}} } message:{Text("השינויים שלא נשמרו כאן יוחלפו רק לאחר שהטעינה תצליח.")}
 }
 private func filterButton(_ title:String,selected:Bool,action:@escaping ()->Void)->some View {
  Button(title,action:action).buttonStyle(.bordered).tint(selected ? Theme.gold : Theme.textBody).accessibilityAddTraits(selected ? .isSelected : [])
 }
 @MainActor private func run(_ action:String) async {
  guard !busy else{return};operation=action;busy=true;error=nil;message=nil;let g=generation,owner=auth.currentUserId
  defer{if g==generation{busy=false}}
  do { let r=try await IntakeRequest.loadSave(auth.client,action:action,patient:patientID,revision:record?.revision,document:draft);guard g==generation,owner==auth.currentUserId else{return};record=r;draft=r.document ?? IntakeDocument();loaded=true;conflict=false;proposals=[];aiDone=false;review=false;reviewIDs=[];if action=="save"{message="האינטייק נשמר"} }
  catch { guard g==generation else{return};conflict=(error as? IntakeFailure) == .conflict;self.error=(error as? IntakeFailure)?.message ?? error.userFacingMessage(fallback:IntakeFailure.failed.message) }
 }
 @MainActor private func suggest() async {
  guard !busy else{return}
  guard hasSavedSummaries != false else {message=IntakeFailure.history.message;return}
  guard loaded else { return }
  operation="suggest";busy=true;message=nil;error=nil;proposals=[];aiDone=false;let g=generation,owner=auth.currentUserId,d=draft
  defer{if g==generation{busy=false}}
  do { let p=try await IntakeRequest.suggestions(auth.client,patient:patientID,document:d,isCurrent:{g==generation && owner==auth.currentUserId});guard g==generation,owner==auth.currentUserId else{return};snapshot=d;proposals=p;aiDone=true;reviewIDs=Set(p.map(\.id));review = !p.isEmpty;openOnly=false }
  catch { if g==generation { self.error=(error as? IntakeFailure)?.message ?? error.userFacingMessage(fallback:IntakeFailure.failed.message) } }
 }
}
private struct IntakeProposalView:View {
 let proposal:IntakeProposal;let disabled:Bool;let skip:()->Void;let apply:(String)->Void
 @State private var editing=false;@State private var text=""
 var body:some View { VStack(alignment:.leading,spacing:12){if proposal.kind=="conflict" {Text("נדרשת בדיקה — קיימת סתירה").font(BrandTypography.headline).foregroundStyle(Theme.error)}
 Text(proposal.kind=="append" ? "תוספת מוצעת לתשובה" : proposal.kind=="conflict" ? "השוו לתשובה שלכם למעלה" : "תשובה מוצעת").font(BrandTypography.caption).foregroundStyle(Theme.textBody)
 Text(proposal.text).fixedSize(horizontal:false,vertical:true)
 DisclosureGroup("על סמך מה?"){Text(proposal.excerpt).font(BrandTypography.footnote).foregroundStyle(Theme.textBody)}
 if proposal.kind=="conflict" {Text("יש לעיין ולערוך את התשובה ידנית.")}else{if editing{TextField("עריכת ההצעה לפני הוספה",text:$text,axis:.vertical).lineLimit(2...8)};Button(proposal.kind=="append" ? "הוספה לתשובה" : "מילוי התשובה"){apply(editing ? text : proposal.text)}.buttonStyle(.borderedProminent).disabled(disabled || (editing ? text : proposal.text).trimmingCharacters(in:.whitespacesAndNewlines).isEmpty);if !editing {Button("עריכה לפני הוספה"){text=proposal.text;editing=true}.disabled(disabled)}}
 Button("דילוג על ההצעה",action:skip).disabled(disabled)
 }.padding(16).background(Theme.brandAccentSoft,in:RoundedRectangle(cornerRadius:12)) }
}


struct PatientIntakeView:View {
 let patientID:String
 var hasSavedSummaries:Bool? = nil
 @Environment(\.dismiss) private var dismiss
 @Environment(AuthManager.self) private var auth
 @State private var dirty=false
 @State private var busy=false
 @State private var confirmClose=false
 var body:some View {
  NavigationStack {
   ScrollView {
    IntakeView(patientID:patientID,hasSavedSummaries:hasSavedSummaries,onDirty:{dirty=$0},onBusy:{busy=$0})
     .id("\(auth.currentUserId ?? "")|\(patientID)")
     .padding(20).frame(maxWidth:.infinity,alignment:.leading)
   }.background(Theme.base).navigationTitle("אינטייק").navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement:.cancellationAction) { Button("סגירה"){if dirty{confirmClose=true}else{dismiss()}}.disabled(busy) } }
  }.environment(\.layoutDirection,.rightToLeft).interactiveDismissDisabled(dirty || busy)
   .alert("לוותר על השינויים?",isPresented:$confirmClose) {
    Button("המשך עריכה",role:.cancel){}
    Button("ויתור על השינויים",role:.destructive){dismiss()}
   } message:{Text("השינויים באינטייק לא נשמרו.")}
   .onChange(of:auth.currentUserId){_,_ in dismiss()}
 }
}
