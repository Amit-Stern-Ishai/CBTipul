import SwiftUI

struct IntakeView: View {
 let patientID:String; let sessionID:String?; let hasSummary:Bool; let visible:Bool; let onDirty:(Bool)->Void
 @Environment(AuthManager.self) private var auth
 @State private var draft = IntakeDocument(); @State private var record:IntakeRecord?
 @State private var loaded = false; @State private var busy = false; @State private var error:String?; @State private var message:String?
 @State private var section = intakeQuestions[0].section; @State private var openOnly = false
 @State private var proposals:[IntakeProposal] = []; @State private var snapshot = IntakeDocument(); @State private var aiDone = false
 @State private var conflict = false; @State private var reloadConfirmation = false; @State private var generation = UUID()
 private var dirty:Bool { loaded && draft != (record?.document ?? IntakeDocument()) }
 private var context:String { "\(auth.currentUserId ?? "")|\(patientID)|\(sessionID ?? "")" }
 private var sections:[String] { intakeQuestions.reduce(into:[]) { if !$0.contains($1.section) { $0.append($1.section) } } }
 var body:some View {
  Group { if visible {
   VStack(alignment:.leading,spacing:16) {
    HStack { Text("שאלות אינטייק").font(BrandTypography.title2);Spacer();Button(busy ? "טוען…" : "שמירה") { Task { await run("save") } }.disabled(!loaded || busy || conflict || !EntitlementState.shared.canWrite) }
    if let error { Text(error).foregroundStyle(Theme.error);Button(conflict ? "טעינת הגרסה העדכנית" : "טעינה מחדש") { if dirty { reloadConfirmation = true } else { Task { await run("load") } } }.disabled(busy) }
    if let message { Text(message).foregroundStyle(Theme.success) }
    if loaded {
     Picker("נושא",selection:$section) { ForEach(sections,id:\.self) { Text($0).tag($0) } }.pickerStyle(.menu)
     Toggle("נושאים פתוחים",isOn:$openOnly)
     if hasSummary && sessionID != nil { Button("הציעו תשובות מהסיכום") { Task { await suggest() } }.disabled(busy || !EntitlementState.shared.canWrite) }
     if aiDone && proposals.isEmpty { Text("אין הצעות נוספות לבדיקה").foregroundStyle(Theme.textBody) }
     ForEach(intakeQuestions.filter { openOnly ? ["unanswered","follow_up"].contains(draft.answer($0.id).status) : $0.section == section }) { q in
      VStack(alignment:.leading,spacing:12) {
       Text(q.label).font(BrandTypography.headline)
       TextField("תשובה",text:Binding(get:{draft.answer(q.id).answer},set:{ value in var a=draft.answer(q.id);a.answer=value;draft.answers[q.id]=a;message=nil }),axis:.vertical).lineLimit(3...12).accessibilityLabel(q.label).padding(12).background(Theme.surface).overlay(RoundedRectangle(cornerRadius:10).stroke(Theme.borderFaint)).disabled(busy || !EntitlementState.shared.canWrite)
       Picker("מצב",selection:Binding(get:{draft.answer(q.id).status},set:{ var a=draft.answer(q.id);a.status=$0;draft.answers[q.id]=a;message=nil })) { ForEach(Array(intakeStatuses.enumerated()),id:\.element) { i,s in Text(intakeStatusLabels[i]).tag(s) } }.disabled(busy || !EntitlementState.shared.canWrite)
       ForEach(proposals.filter{$0.id == q.id}) { p in IntakeProposalView(proposal:p,current:draft.answer(q.id).answer,disabled:busy || !EntitlementState.shared.canWrite) { text in do { try draft.apply(p,snapshot:snapshot,text:text);proposals.removeAll{$0.id == p.id};message=nil } catch { self.error=(error as? IntakeFailure)?.message ?? IntakeFailure.failed.message } } }
       Divider()
      }.padding(.vertical,8)
     }
     if !proposals.isEmpty { Text("עברו בין הנושאים כדי לעיין בכל ההצעות.").font(BrandTypography.footnote).foregroundStyle(Theme.textBody) }
    }
   }.padding(.vertical,12)
  }}
  .task(id:context) { loaded=false;draft=IntakeDocument();record=nil;generation=UUID();proposals=[];aiDone=false;busy=false;await run("load") }
  .onChange(of:dirty) { _,value in onDirty(value) }
  .onDisappear { generation=UUID() }
  .alert("לטעון את הגרסה השמורה?",isPresented:$reloadConfirmation) { Button("ביטול",role:.cancel){};Button("טעינה מחדש",role:.destructive){Task{await run("load")}} } message:{Text("השינויים שלא נשמרו כאן יוחלפו רק לאחר שהטעינה תצליח.")}
 }
 @MainActor private func run(_ action:String) async {
  guard !busy else{return};busy=true;error=nil;message=nil;let g=generation,owner=auth.currentUserId
  defer{if g==generation{busy=false}}
  do { let r=try await IntakeRequest.loadSave(auth.client,action:action,patient:patientID,revision:record?.revision,document:draft);guard g==generation,owner==auth.currentUserId else{return};record=r;draft=r.document ?? IntakeDocument();loaded=true;conflict=false;proposals=[];aiDone=false;if action=="save"{message="האינטייק נשמר"} }
  catch { guard g==generation else{return};conflict=(error as? IntakeFailure) == .conflict;self.error=(error as? IntakeFailure)?.message ?? error.userFacingMessage(fallback:IntakeFailure.failed.message) }
 }
 @MainActor private func suggest() async {
  guard !busy,let sessionID else{return};busy=true;error=nil;proposals=[];aiDone=false;let g=generation,owner=auth.currentUserId,d=draft
  defer{if g==generation{busy=false}}
  do { let p=try await IntakeRequest.suggestions(auth.client,patient:patientID,session:sessionID,document:d,isCurrent:{g==generation && owner==auth.currentUserId});guard g==generation,owner==auth.currentUserId else{return};snapshot=d;proposals=p;aiDone=true }
  catch { if g==generation { self.error=(error as? IntakeFailure)?.message ?? error.userFacingMessage(fallback:IntakeFailure.failed.message) } }
 }
}
private struct IntakeProposalView:View {
 let proposal:IntakeProposal;let current:String;let disabled:Bool;let apply:(String)->Void
 @State private var editing=false;@State private var text=""
 var body:some View { VStack(alignment:.leading,spacing:12){Text(proposal.kind=="conflict" ? "הצעה לבדיקה — קיימת סתירה" : "הצעה מהסיכום").font(BrandTypography.headline)
 if proposal.kind != "fill" { Text("התשובה הקיימת").font(BrandTypography.caption);Text(current);Text("הטקסט המוצע").font(BrandTypography.caption) }
 Text(proposal.text).fixedSize(horizontal:false,vertical:true)
 DisclosureGroup("על סמך מה?"){Text(proposal.excerpt).font(BrandTypography.footnote).foregroundStyle(Theme.textBody)}
 if proposal.kind=="conflict" {Text("יש לעיין ולערוך את התשובה ידנית.")}else{if editing{TextField("עריכת ההצעה לפני הוספה",text:$text,axis:.vertical).lineLimit(2...8)};Button(proposal.kind=="append" ? "הוספה לתשובה" : "מילוי התשובה"){apply(editing ? text : proposal.text)}.disabled(disabled);Button("עריכה לפני הוספה"){text=proposal.text;editing=true}.disabled(disabled)}
 }.padding(16).background(Theme.brandAccentSoft,in:RoundedRectangle(cornerRadius:12)) }
}
