import SwiftUI

struct DownwardArrowView: View {
    let patientID: String
    @Environment(AuthManager.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [ArrowMetadata] = []
    @State private var loaded = false
    @State private var id: String?
    @State private var record: ArrowRecord?
    @State private var draft = ArrowDocument()
    @State private var backup: ArrowDocument?
    @State private var editing = false
    @State private var busy = false
    @State private var conflict = false
    @State private var uncertain = false
    @State private var error: String?
    @State private var discard = false
    @State private var reload = false
    @State private var pending: String?
    @State private var copyBelief = false
    @State private var request: Task<Void, Never>?
    private var dirty: Bool { editing && draft != (record?.document ?? ArrowDocument()) }
    private var canWrite: Bool { auth.isTherapistAuthenticated && EntitlementState.shared.canWrite }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if busy { ProgressView() }
                    if id != nil { Button("כל הדפים") { leave("list") }.disabled(busy) }
                    if let error {
                        Text(error).foregroundStyle(Theme.error)
                        Button(uncertain ? "בדיקת השמירה" : conflict ? "טעינת הגרסה העדכנית" : "ניסיון נוסף") {
                            if uncertain { run("check") } else if conflict { reload = true } else { run(id == nil ? "list" : editing ? "save" : "load") }
                        }.disabled(busy)
                    }
                    if backup != nil { Button("חזרה לשינויים שלי") { draft = backup!; backup = nil; editing = true } }
                    if id == nil && loaded {
                        ForEach(rows) { row in Button { id = row.id; record = nil; draft = ArrowDocument(); run("load") } label: { HStack { Text("חץ אנכי"); Spacer(); Text(String(row.created_at.prefix(10))) }.padding(.vertical, 12) } }
                        if rows.isEmpty { Text("אין עדיין דפים שמורים.").foregroundStyle(Theme.textBody) }
                    }
                    if id != nil {
                        if let record { Text(String(record.created_at.prefix(10))).font(BrandTypography.footnote).foregroundStyle(Theme.textBody) }
                        if !editing && record != nil && canWrite { Button("עריכה") { editing = true } }
                        if editing { Button("ביטול עריכה") { leave("cancel") } }
                        documentView
                        if editing && !draft.isValid { Text("יש למלא כל שאלה. מגבלות האורך: אירוע 10,000, שאלה 1,000, תשובה 3,000 ואמונת יסוד 500 תווים.").font(BrandTypography.footnote).foregroundStyle(Theme.error) }
                        if editing { Button("שמירה") { run("save") }.buttonStyle(.pressableProminent).disabled(busy || !canWrite || !draft.isValid || conflict || uncertain) }
                        else if let belief = record?.document.core_belief, !belief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, canWrite { Button("הוספה להמשגה") { copyBelief = true }.buttonStyle(.bordered) }
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }.themedScreen().navigationTitle("חץ אנכי").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("סגירה") { leave("close") }.disabled(busy) }
                ToolbarItem(placement: .primaryAction) { if canWrite { Button("דף חדש") { leave("new") }.disabled(busy) } }
            }
            .confirmationDialog("יש שינויים שלא נשמרו או שמירה שלא אושרה. לצאת מהטיוטה?", isPresented: $discard, titleVisibility: .visible) { Button("יציאה מהטיוטה", role: .destructive) { performLeave(pending ?? "close") }; Button("המשך עריכה", role: .cancel) {} }
            .confirmationDialog("לטעון את הגרסה העדכנית? השינויים יישמרו כעותק כאן.", isPresented: $reload, titleVisibility: .visible) { Button("טעינה ושמירת עותק") { backup = draft; run("load") }; Button("ביטול", role: .cancel) {} }
            .sheet(isPresented: $copyBelief) { PatientConceptualizationView(patientID: patientID, initialCoreBelief: record?.document.core_belief) }
        }.environment(\.layoutDirection, .rightToLeft).interactiveDismissDisabled(dirty || uncertain || busy)
        .task { if !loaded { run("list") } }.onDisappear { request?.cancel() }
        .onChange(of: auth.currentUserId) { _, _ in request?.cancel(); draft = ArrowDocument(); record = nil; dismiss() }
    }
    private var documentView: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("אירוע").font(BrandTypography.headline)
            if editing { field("אירוע", text: $draft.event) } else { reading(draft.event, empty: "לא צוין אירוע") }
            ForEach(draft.steps.indices, id: \.self) { i in
                Image(systemName: "arrow.down").foregroundStyle(Theme.textBody).frame(maxWidth: .infinity).accessibilityHidden(true)
                if editing {
                    Text("שאלה \(i + 1)").font(BrandTypography.headline)
                    field("שאלה \(i + 1)", text: $draft.steps[i].question)
                    Text("תשובה \(i + 1)").font(BrandTypography.footnote)
                    field("תשובה \(i + 1)", text: $draft.steps[i].answer)
                } else { Text(draft.steps[i].question).font(BrandTypography.headline); reading(draft.steps[i].answer, empty: "טרם נכתבה תשובה") }
            }
            if editing { Button("הוספת שאלה", systemImage: "plus") { draft.steps.append(ArrowStep()) }.disabled(busy || draft.steps.count >= 50) }
            Divider(); Text("אמונת יסוד").font(BrandTypography.headline)
            if editing { field("אמונת יסוד", text: Binding(get: { draft.core_belief ?? "" }, set: { draft.core_belief = $0.isEmpty ? nil : $0 })) }
            else { reading(draft.core_belief ?? "", empty: "טרם נוסחה אמונת יסוד") }
        }
    }
    private func field(_ label: String, text: Binding<String>) -> some View { TextField(label, text: text, axis: .vertical).lineLimit(2...12).font(BrandTypography.body).padding(12).background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10)).accessibilityLabel(label).disabled(busy) }
    private func reading(_ text: String, empty: String) -> some View { Text(text.isEmpty ? empty : text).font(BrandTypography.body).foregroundStyle(Theme.textBody).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
    private func leave(_ action: String) { if dirty || uncertain { pending = action; discard = true } else { performLeave(action) } }
    private func performLeave(_ action: String) { error = nil; conflict = false; uncertain = false; backup = nil; if action == "close" { dismiss() } else if action == "new" { id = UUID().uuidString; record = nil; draft = ArrowDocument(); editing = true } else if action == "cancel", let record { draft = record.document; editing = false } else { id = nil; record = nil; editing = false; run("list") } }
    private func accept(_ value: ArrowRecord) { record = value; id = value.id; draft = value.document; editing = false; conflict = false; uncertain = false }
    private func run(_ action: String) {
        guard !busy, auth.isTherapistAuthenticated else { return }
        if action == "save" && (!canWrite || !draft.isValid || uncertain || conflict) { return }
        busy = true; error = nil; let owner = auth.currentUserId; let submitted = draft; let selectedID = id; let first = record == nil
        request = Task { @MainActor in
            defer { if !Task.isCancelled && auth.currentUserId == owner { busy = false } }
            do {
                if action == "list" {
                    let items = try await ArrowRequest.list(auth.client, patient: patientID); guard !Task.isCancelled, auth.currentUserId == owner else { return }; rows = items; loaded = true
                    if items.count == 1 { let value = try await ArrowRequest.record(auth.client, action: "load", patient: patientID, id: items[0].id); guard !Task.isCancelled else { return }; accept(value) }
                    else if items.isEmpty && canWrite { performLeave("new") }
                } else if let selectedID {
                    if action == "check" {
                        let items = try await ArrowRequest.list(auth.client, patient: patientID)
                        guard !Task.isCancelled, auth.currentUserId == owner else { return }
                        if !items.contains(where: { $0.id.lowercased() == selectedID.lowercased() }) { uncertain = false; error = "הדף לא נמצא בשרת. אפשר לנסות לשמור שוב."; return }
                        let value = try await ArrowRequest.record(auth.client, action: "load", patient: patientID, id: selectedID)
                        guard !Task.isCancelled else { return }
                        if value.document == draft { accept(value) } else { uncertain = false; conflict = true; error = "נמצאה גרסה שמורה. יש לטעון אותה לפני שמירה. השינויים שלך נשארו כאן." }
                    } else {
                        let value = try await ArrowRequest.record(auth.client, action: action, patient: patientID, id: selectedID, revision: record?.revision, document: action == "save" ? submitted : nil)
                        guard !Task.isCancelled, auth.currentUserId == owner else { return }; accept(value)
                    }
                }
            } catch {
                guard !Task.isCancelled, auth.currentUserId == owner else { return }
                conflict = (error as? ConceptFailure) == .conflict
                if action == "save" && first && !conflict && (error as? ConceptFailure) != .access { uncertain = true }
                self.error = conflict ? "הדף השתנה במכשיר אחר. השינויים שלך נשארו כאן." : (error as? ConceptFailure) == .access ? "אין הרשאה לפעולה זו." : "לא הצלחנו להשלים את הפעולה. השינויים שלך נשארו כאן."
            }
        }
    }
}
