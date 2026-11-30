import SwiftUI

@MainActor struct ExposureAttemptsView: View {
 let patientID: String?
 var stagePreview:PracticeRecord?=nil
 var stagePart="before"
 var onStageSave:((PracticeRecord)->Void)?=nil
 @Environment(AuthManager.self) private var auth
 @Environment(\.dismiss) private var dismiss
 @Environment(\.scenePhase) private var phase
 @State private var rows: [PracticeRecord] = []
 @State private var record: PracticeRecord?
 @State private var id: String?
 @State private var part = "situation"
 @State private var situation = PracticeSituation()
 @State private var before = PracticeBefore()
 @State private var after = PracticeAfter()
 @State private var feelings: [DiaryFeelingDraft] = []
 @State private var loadingRecord = false
 @State private var editing = false
 @State private var busy = false
 @State private var active = true
 @State private var blocked = false
 @State private var denied = false
 @State private var uncertain = false
 @State private var error: String?
 @State private var options: [PracticeOption] = []
 @State private var picker = false
 @State private var confirm: String?
 @State private var backup: PracticeDraft?
 private struct PracticeDraft { let situation: PracticeSituation; let before: PracticeBefore; let after: PracticeAfter }
 private var review: Bool {
#if DEBUG
 stagePreview != nil || ProcessInfo.processInfo.arguments.contains("-ExposurePracticeReview")
#else
 false
#endif
 }
 private var canWrite: Bool { if review { return true }; return patientID == nil ? EntitlementState.shared.canPatientWrite : auth.isTherapistAuthenticated && EntitlementState.shared.canWrite }
 private var dirty: Bool { editing && (part == "situation" ? situation != (record?.situation ?? PracticeSituation()) : part == "before" ? before != (record?.before ?? PracticeBefore()) : after != (record?.after ?? PracticeAfter())) }
 var body: some View {
  NavigationStack {
   List {
    listContent
   }.disabled(busy).scrollContentBackground(.hidden).background(Theme.base).font(BrandTypography.body)
   .navigationTitle("חשיפות").navigationBarTitleDisplayMode(.inline)
   .toolbar {
    ToolbarItem(placement: .cancellationAction) { Button("סגירה") { ask("close") }.disabled(busy) }
    ToolbarItemGroup(placement: .primaryAction) {
     if id != nil && stagePreview == nil { Button("היסטוריה") { ask("history") }.disabled(busy) }
     if canWrite && !denied && stagePreview == nil { Button("ניסיון חדש") { ask("new") }.disabled(busy) }
    }
    ToolbarItem(placement: .bottomBar) { if id != nil && !loadingRecord && !denied && canWrite { Button(editing ? "ביטול עריכה" : "עריכה") { if editing { ask("cancel") } else { editing = true } }.disabled(busy) } }
   }
   .confirmationDialog("יש שינויים שלא נשמרו. לצאת בלי לשמור?", isPresented: confirming, titleVisibility: .visible) { confirmationActions }
  }.environment(\.layoutDirection,.rightToLeft).interactiveDismissDisabled(dirty || uncertain || busy)
  .task { active = true; run(stagePreview == nil ? "list" : "load") }.onDisappear { active = false }
  .onChange(of: auth.currentUserId) { _,_ in active = false; rows = []; record = nil; dismiss() }
  .onChange(of: phase) { _,p in if p == .active && patientID == nil && !busy { run("access") } }
  .onChange(of: feelings) { _,value in before.feelings = value.map { DiaryFeeling(name:$0.name,intensity:$0.intensity ?? 80) } }
 }
 private var confirming: Binding<Bool> { Binding<Bool>(get:{confirm != nil},set:{ value in if !value { confirm = nil } }) }
 @ViewBuilder private var confirmationActions: some View {
  Button(role:.destructive,action:confirmAction) { Text("המשך") }
  Button(role:.cancel) { confirm = nil } label: { Text("ביטול") }
 }
 private func confirmAction() { guard let action = confirm else { return }; confirm = nil; perform(action) }
 @ViewBuilder private var listContent: some View {
    if busy { ProgressView() }
    if let error { Section { Text(error).foregroundStyle(Theme.error); Button(uncertain ? "בדיקת השמירה" : "ניסיון נוסף") { if uncertain { run("check") } else if picker { run("options") } else if blocked && id != nil { ask("reload") } else { run(id == nil ? "list" : "load") } }.disabled(busy) } }
    if backup != nil && !denied { Button("חזרה לשינויים שלי") { if let backup { situation = backup.situation; before = backup.before; after = backup.after; feelings = before.feelings.map { DiaryFeelingDraft(persisted:$0) }; self.backup = nil; editing = true } } }
    if !denied {
     if id == nil {
      if rows.isEmpty && !busy { Text("אין עדיין ניסיונות. כל חזרה נשמרת בנפרד.") }
      ForEach(rows) { row in historyRow(row) }
     } else if !loadingRecord {
      if let record { situationHeader(record.situation.text) }
      if part == "situation" { situationSection } else if part == "before" { beforeSections } else { afterSections }
      if editing { saveButton }
     }
    }
 }
 private var saveButton: some View {
  let title = part == "situation" ? "שמירת המצב" : part == "before" ? "שמירת לפני" : "שמירת אחרי"
  return Button(title) { run("save_" + part) }.disabled(busy || blocked || uncertain || !canWrite || !validDate)
 }
 private func situationHeader(_ text: String) -> some View {
  Section { Text(text).textSelection(.enabled); partPicker }
 }
 private var partPicker: some View {
  Picker("חלקי החשיפה", selection: Binding<String>(get: { part }, set: { value in ask(value) })) {
   if stagePreview == nil { Text("המצב").tag("situation") }
   if stagePreview == nil || stagePart == "before" { Text("לפני").tag("before") }
   if stagePreview == nil || stagePart == "after" { Text("אחרי").tag("after") }
  }.pickerStyle(.segmented)
 }
 private func historyRow(_ row: PracticeRecord) -> some View {
  let title = row.situation.text.isEmpty ? "חשיפה ללא תיאור" : row.situation.text
  let status = "לפני: " + (row.before_revision == nil ? "טרם מולא" : "נשמר") + " · אחרי: " + (row.after_revision == nil ? "טרם מולא" : "נשמר")
  return Button { id = row.id; record = nil; loadingRecord = true; run("load") } label: {
   VStack(alignment:.leading,spacing:6) { Text(title); Text(String(row.created_at.prefix(10))).font(BrandTypography.caption); Text(status).font(BrandTypography.caption) }
  }
 }
 private var validDate: Bool { let d = part == "before" ? before.date : part == "after" ? after.date : nil; guard let d else { return true }; let f = DateFormatter(); f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false; return f.date(from:d).map { f.string(from:$0) == d } ?? false }
 @ViewBuilder private var situationSection: some View {
  Section("המצב") {
   if editing {
    Button("כתיבה חופשית") { situation.hierarchy_item_id = nil; picker = false; blocked = false }
    Button("בחירה ממדרג חשיפות") { picker = true; run("options") }
    if situation.hierarchy_item_id != nil { Text("מקושר למדרג · כתיבה חופשית מסירה את הקישור.").font(BrandTypography.caption) }
    if picker { ForEach(options) { option in Button(option.situation) { situation = PracticeSituation(text:option.situation,hierarchy_item_id:option.id); picker = false; blocked = false } } }
   }
   field("תיאור המצב",$situation.text)
  }
 }
 @ViewBuilder private var beforeSections: some View {
  Section("תאריך") { dateField(Binding(get:{before.date},set:{before.date=$0})) }
  Section("מחשבות אוטומטיות") { strings($before.automatic_thoughts) }
  Section("רגשות") { if editing { DiaryFeelingsEditor(drafts:$feelings) } else { ForEach(Array(before.feelings.enumerated()),id:\.offset) { _,f in Text("\(f.name) · \(f.intensity)%") } } }
  Section("טעויות חשיבה") { if editing { DiaryThinkingErrorPicker(selection:Binding(get:{before.thinking_errors.compactMap(ThinkingError.init(rawValue:))},set:{before.thinking_errors=$0.map(\.rawValue)})) } else { ForEach(before.thinking_errors,id:\.self) { Text(ThinkingError(rawValue:$0)?.title ?? $0) } } }
  Section("מחשבות חלופיות") { if !before.automatic_thoughts.isEmpty { DisclosureGroup("המחשבות האוטומטיות") { ForEach(Array(before.automatic_thoughts.enumerated()),id:\.offset) { Text($0.element) } } }; strings($before.alternative_thoughts); DisclosureGroup("שאלות לעזרה") { Text(PracticeHelp.questions) } }
  Section("תגובה רציונלית") { field("תגובה רציונלית",$before.rational_response) }
  Section("מטרה התנהגותית") { field("מטרה התנהגותית",$before.behavioral_goal) }
 }
 @ViewBuilder private var afterSections: some View {
  Section("תאריך") { dateField(Binding(get:{after.date},set:{after.date=$0})) }
  if let saved = record?.before { Section { DisclosureGroup("לעיון: המטרה והציפיות לפני החשיפה") { Text(saved.behavioral_goal); ForEach(Array(saved.automatic_thoughts.enumerated()),id:\.offset) { Text($0.element) }; Text(saved.rational_response) } } }
  Section("אילו מטרות הושגו?") { field("אילו מטרות הושגו?",$after.goals_achieved) }
  Section("הציפיות מול המציאות") { field("מה קרה לעומת הציפיות?",$after.predictions_observed) }
  Section("ההבניה הקוגניטיבית") { field("כיצד עזרה ההבניה?",$after.reframing_help) }
  Section("מחשבות בלתי צפויות") { field("אילו מחשבות עלו וכיצד הגבת?",$after.unexpected_thoughts_and_response) }
  Section("מה למדתי?") { field("מה למדתי?",$after.lessons_learned) }
 }
 @ViewBuilder private func field(_ label: String,_ value: Binding<String>) -> some View { if editing { TextField(label,text:value,axis:.vertical).lineLimit(3...12).accessibilityLabel(label) } else { Text(value.wrappedValue.isEmpty ? "טרם מולא" : value.wrappedValue).fixedSize(horizontal:false,vertical:true).textSelection(.enabled) } }
 @ViewBuilder private func strings(_ values: Binding<[String]>) -> some View { ForEach(values.wrappedValue.indices,id:\.self) { i in field("מחשבה \(i+1)",Binding(get:{values.wrappedValue[i]},set:{values.wrappedValue[i]=$0})); if editing { Button("הסרה",role:.destructive) { values.wrappedValue.remove(at:i) } } }; if editing { Button("הוספה") { values.wrappedValue.append("") } } }
 @ViewBuilder private func dateField(_ value: Binding<String?>) -> some View {
  let formatter = DateFormatter()
  let _ = { formatter.locale = Locale(identifier:"en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd" }()
  if editing {
   if value.wrappedValue != nil {
    DatePicker("תאריך", selection: Binding<Date>(get: { formatter.date(from:value.wrappedValue ?? "") ?? Date() }, set: { value.wrappedValue = formatter.string(from:$0) }), displayedComponents:.date)
    Button("ללא תאריך") { value.wrappedValue = nil }
   } else { Button("בחירת תאריך") { value.wrappedValue = formatter.string(from:Date()) } }
  } else { Text(value.wrappedValue ?? "לא צוין") }
 }

 private func ask(_ action: String) { if dirty || uncertain { confirm = action } else { perform(action) } }
 private func perform(_ action:String) {
  if action == "close" { dismiss(); return }
  if action == "reload" { backup = PracticeDraft(situation:situation,before:before,after:after); run("load"); return }
  if action == "new" { loadingRecord = false; id = UUID().uuidString; record = nil; situation = PracticeSituation(); before = PracticeBefore(); after = PracticeAfter(); part = "situation"; editing = true; backup = nil }
  else if action == "history" { id = nil; editing = false; backup = nil; run("list") }
  else { situation = record?.situation ?? PracticeSituation(); before = record?.before ?? PracticeBefore(); after = record?.after ?? PracticeAfter(); if action == "cancel" { editing = false; if record == nil { id = nil } } else { part = action; editing = action == "before" ? record?.before == nil : action == "after" ? record?.after == nil : false } }
  feelings = before.feelings.map { DiaryFeelingDraft(persisted:$0) }; uncertain = false; blocked = false; error = nil
 }
 private func accept(_ r: PracticeRecord) { loadingRecord = false; record = r; id = r.id; situation = r.situation; before = r.before ?? PracticeBefore(); after = r.after ?? PracticeAfter(); feelings = before.feelings.map { DiaryFeelingDraft(persisted:$0) }; editing = false; picker = false; blocked = false; uncertain = false; rows.removeAll { $0.id == r.id }; rows.append(r); rows.sort { $0.created_at > $1.created_at } }
 private func run(_ action:String) {
#if DEBUG
  if review {
   let sample = stagePreview ?? PracticeRecord(id:"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",patient_id:"11111111-1111-4111-8111-111111111111",created_at:"2026-11-29T10:00:00Z",updated_at:"2026-11-29T10:00:00Z",situation:PracticeSituation(text:"לשאול שאלה קצרה בקבוצה — דוגמה",hierarchy_item_id:nil),before:PracticeBefore(date:nil,automatic_thoughts:["אולי לא יבינו את השאלה שלי"],feelings:[DiaryFeeling(name:"חשש",intensity:0)],thinking_errors:[],alternative_thoughts:["מותר לשאול גם אם הניסוח אינו מושלם"],rational_response:"אפשר לעצור ולנסח שוב",behavioral_goal:"לשאול שאלה אחת"),after:nil,situation_revision:"s",before_revision:"b",after_revision:nil)
   if action == "list" { rows = [sample] }
   else if action == "load" { accept(sample); part = stagePreview == nil ? "before" : stagePart;if stagePreview != nil { editing=true } }
   else if action.hasPrefix("save_") { let r = PracticeRecord(id:id ?? sample.id,patient_id:sample.patient_id,created_at:sample.created_at,updated_at:sample.updated_at,situation:situation,before:part == "before" ? before : record?.before,after:part == "after" ? after : record?.after,situation_revision:"s2",before_revision:part == "before" ? "b2" : record?.before_revision,after_revision:part == "after" ? "a2" : record?.after_revision); accept(r);onStageSave?(r) }
   return
  }
#endif

  guard !busy, let owner = auth.currentUserId else { return }; busy = true; error = nil
  Task { @MainActor in
   defer { if active && owner == auth.currentUserId { busy = false } }
   do {
    if action == "list" || action == "access" || action == "check" { let r = try await PracticeRequest.list(auth.client,patient:patientID); guard active,owner == auth.currentUserId else { return }; denied = false
     if action == "check",let id { if r.contains(where:{$0.id.lowercased()==id.lowercased()}) { let found = try await PracticeRequest.record(auth.client,patient:patientID,id:id); guard active,owner == auth.currentUserId else { return }; backup = PracticeDraft(situation:situation,before:before,after:after); accept(found) } else { uncertain = false; error = "הניסיון לא נמצא בשרת. אפשר לשמור שוב." } } else { rows = r }; return
    }
    if action == "options" { let r: PracticeOptions = try await PracticeRequest.call(auth.client,PracticeRequest.body("hierarchy_options",patient:patientID)); guard active,owner == auth.currentUserId else { return }; options = r.items; return }
    guard let id else { return }; if action.hasPrefix("save_") && !canWrite { throw PracticeFailure.access }
    let wasNew = record == nil
    let revision = part == "situation" ? record?.situation_revision : part == "before" ? record?.before_revision : record?.after_revision
    let document = part == "situation" ? situation.json : part == "before" ? before.json : after.json
    let r = try await PracticeRequest.record(auth.client,action:action,patient:patientID,id:id,revision:revision,document:document)
    guard active,owner == auth.currentUserId else { return }; accept(r); denied = false
    if action == "load" && wasNew { part = r.before != nil ? "before" : r.after != nil ? "after" : "before"; editing = r.before == nil && r.after == nil && canWrite }
    if action == "save_situation" && wasNew { part = "before"; editing = true }
   } catch {
    guard active,owner == auth.currentUserId else { return }
    switch error {
    case PracticeFailure.conflict: blocked = true; self.error = "הטופס השתנה במכשיר אחר. השינויים נשארו כאן."; confirm = nil
    case PracticeFailure.hierarchy: blocked = true; picker = true; options = []; self.error = "המדרג השתנה. יש לרענן ולבחור את המצב מחדש."
    case PracticeFailure.access: denied = true; blocked = true; self.error = "אין כרגע גישה לחשיפות. אפשר לבדוק שוב."
    default: if action == "save_situation" && record == nil { uncertain = true }; self.error = "לא ניתן לאשר שהפעולה הושלמה. השינויים נשארו כאן."
    }
   }
  }
 }
}
enum PracticeHelp { static let questions = "מה הן הראיות שיש לי?\nהאם אני בטוח/ה במאה אחוז?\nהאם קיים הסבר אחר אפשרי?\nהאם אני מחזיק/ה בכדור בדולח?\nמה הדבר הכי גרוע שעלול לקרות, ועד כמה זה גרוע?\nהאם יש נקודת השקפה אחרת?\nהאם הדבר בהכרח יוביל לתוצאה שציפיתי לה?" }
