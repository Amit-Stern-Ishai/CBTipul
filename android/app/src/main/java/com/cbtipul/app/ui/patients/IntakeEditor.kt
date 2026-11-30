package com.cbtipul.app.ui.patients
import androidx.compose.runtime.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.data.*
import com.cbtipul.app.ui.theme.Theme
import kotlinx.coroutines.launch
import kotlinx.coroutines.CancellationException

@Composable fun IntakeEditor(app:CbTipulApp,patient:String,session:String?,hasSummary:Boolean,visible:Boolean,onDirty:(Boolean)->Unit){
 val owner=app.authRepository.currentUserId();val service=remember(app){IntakeService(app.authRepository.supabaseClient,app.aiConsentStore)};val scope=rememberCoroutineScope()
 var draft by remember(owner,patient){mutableStateOf(IntakeDocument())};var record by remember(owner,patient){mutableStateOf<IntakeRecord?>(null)};var loaded by remember(owner,patient){mutableStateOf(false)}
 var busy by remember{mutableStateOf(false)};var error by remember{mutableStateOf<String?>(null)};var message by remember{mutableStateOf<String?>(null)};var conflict by remember{mutableStateOf(false)}
 var section by remember{mutableStateOf(intakeQuestions.first().section)};var sectionMenu by remember{mutableStateOf(false)};var open by remember{mutableStateOf(false)};var reload by remember{mutableStateOf(false)}
 var proposals by remember{mutableStateOf(emptyList<IntakeProposal>())};var snapshot by remember{mutableStateOf(IntakeDocument())};var aiDone by remember{mutableStateOf(false)}
 val context=remember(owner,patient,session){java.util.concurrent.atomic.AtomicBoolean(true)}
 DisposableEffect(context){busy=false;proposals=emptyList();aiDone=false;onDispose{context.set(false)}}
 val dirty=loaded&&draft!=(record?.document?:IntakeDocument());LaunchedEffect(dirty){onDirty(dirty)}
 val canWrite=Entitlements.state.collectAsState().value.canWrite
 fun run(action:String){if(busy)return;busy=true;error=null;message=null;scope.launch{try{val r=service.loadSave(action,patient,record?.revision,draft);if(context.get()&&owner==app.authRepository.currentUserId()){record=r;draft=r.document?:IntakeDocument();loaded=true;conflict=false;proposals=emptyList();aiDone=false;if(action=="save")message="האינטייק נשמר"}}catch(e:Exception){if(context.get()&&e !is CancellationException){error=(e as? IntakeFailure)?.label?:IntakeFailure("failed").label;conflict=(e as? IntakeFailure)?.code=="revision_conflict"}}finally{if(context.get())busy=false}}}
 LaunchedEffect(owner,patient,session){loaded=false;run("load")}
 if(visible)Column(verticalArrangement=Arrangement.spacedBy(16.dp),modifier=Modifier.fillMaxWidth()){
  Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween){Text("שאלות אינטייק",style=MaterialTheme.typography.titleLarge);Button(onClick={run("save")},enabled=loaded&&!busy&&!conflict&&canWrite){Text(if(busy)"טוען…" else "שמירה")}}
  error?.let{Text(it,color=Theme.colors.error);TextButton(onClick={if(dirty)reload=true else run("load")},enabled=!busy){Text(if(conflict)"טעינת הגרסה העדכנית" else "טעינה מחדש")}}
  message?.let{Text(it,color=Theme.colors.success)}
  if(loaded){
   Box{TextButton(onClick={sectionMenu=true}){Text(section)};DropdownMenu(expanded=sectionMenu,onDismissRequest={sectionMenu=false}){intakeQuestions.map{it.section}.distinct().forEach{s->DropdownMenuItem(text={Text(s)},onClick={section=s;open=false;sectionMenu=false})}}}
   Row{Switch(checked=open,onCheckedChange={open=it});Text("נושאים פתוחים",modifier=Modifier.padding(12.dp))}
   if(hasSummary&&session!=null)TextButton(enabled=!busy&&canWrite,onClick={busy=true;error=null;proposals=emptyList();aiDone=false;val d=draft;scope.launch{try{val p=service.suggestions(patient,session,d){context.get()&&owner==app.authRepository.currentUserId()};if(context.get()&&owner==app.authRepository.currentUserId()){snapshot=d;proposals=p;aiDone=true}}catch(e:Exception){if(context.get()&&e !is CancellationException&&e !is com.cbtipul.app.model.ConsentDeclinedException)error=(e as? IntakeFailure)?.label?:IntakeFailure("failed").label}finally{if(context.get())busy=false}}}){Text("הציעו תשובות מהסיכום")}
   if(aiDone&&proposals.isEmpty())Text("אין הצעות נוספות לבדיקה")
   intakeQuestions.filter{if(open)draft.answer(it.id).status in listOf("unanswered","follow_up") else it.section==section}.forEach{q->key(q.id){val a=draft.answer(q.id);var statusMenu by remember{mutableStateOf(false)}
    Column(verticalArrangement=Arrangement.spacedBy(12.dp),modifier=Modifier.fillMaxWidth().padding(vertical=8.dp)){
     Text(q.label,style=MaterialTheme.typography.titleMedium)
     OutlinedTextField(value=a.answer,onValueChange={if(it.length<=10000){draft=draft.copy(answers=draft.answers+(q.id to a.copy(answer=it)));message=null}},minLines=3,modifier=Modifier.fillMaxWidth().semantics { contentDescription = q.label },enabled=!busy&&canWrite)
     Box{TextButton(onClick={statusMenu=true},enabled=!busy&&canWrite){Text(intakeStatuses[a.status]?:"")};DropdownMenu(expanded=statusMenu,onDismissRequest={statusMenu=false}){intakeStatuses.forEach{(s,l)->DropdownMenuItem(text={Text(l)},onClick={draft=draft.copy(answers=draft.answers+(q.id to a.copy(status=s)));statusMenu=false;message=null})}}}
     proposals.filter{it.question_id==q.id}.forEach{p->IntakeProposalRow(p,a.answer,!busy&&canWrite){text->try{draft=draft.apply(p,snapshot,text);proposals=proposals.filter{it!=p};message=null}catch(e:Exception){error=(e as? IntakeFailure)?.label?:IntakeFailure("failed").label}}}
     HorizontalDivider()
    }
   }}
   if(proposals.isNotEmpty())Text("עברו בין הנושאים כדי לעיין בכל ההצעות.",style=MaterialTheme.typography.bodySmall)
  }
 }
 if(reload)AlertDialog(onDismissRequest={reload=false},title={Text("לטעון את הגרסה השמורה?")},text={Text("השינויים שלא נשמרו כאן יוחלפו רק לאחר שהטעינה תצליח.")},confirmButton={TextButton(onClick={reload=false;run("load")}){Text("טעינה מחדש")}},dismissButton={TextButton(onClick={reload=false}){Text("ביטול")}})
}
@Composable private fun IntakeProposalRow(p:IntakeProposal,current:String,enabled:Boolean,apply:(String)->Unit){var expanded by remember(p){mutableStateOf(false)};var edit by remember(p){mutableStateOf(false)};var text by remember(p){mutableStateOf(p.text)}
 Surface(color=Theme.colors.surface,shape=MaterialTheme.shapes.medium){Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){
 Text(if(p.kind=="conflict")"הצעה לבדיקה — קיימת סתירה" else "הצעה מהסיכום",style=MaterialTheme.typography.titleMedium)
 if(p.kind!="fill"){Text("התשובה הקיימת",style=MaterialTheme.typography.labelMedium);Text(current);Text("הטקסט המוצע",style=MaterialTheme.typography.labelMedium)};Text(p.text)
 TextButton(onClick={expanded=!expanded}){Text("על סמך מה?")};if(expanded)Text(p.excerpt,style=MaterialTheme.typography.bodySmall)
 if(p.kind=="conflict")Text("יש לעיין ולערוך את התשובה ידנית.") else{if(edit)OutlinedTextField(value=text,onValueChange={if(it.length<=1500)text=it},label={Text("עריכת ההצעה לפני הוספה")},modifier=Modifier.fillMaxWidth());TextButton(onClick={apply(text)},enabled=enabled){Text(if(p.kind=="append")"הוספה לתשובה" else "מילוי התשובה")};TextButton(onClick={edit=true},enabled=enabled){Text("עריכה לפני הוספה")}}
 }}
}
