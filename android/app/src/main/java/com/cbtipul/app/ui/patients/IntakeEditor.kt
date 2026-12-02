package com.cbtipul.app.ui.patients
import androidx.compose.runtime.*
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.cbtipul.app.auth.AuthSession
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.horizontalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.ui.Alignment
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.material3.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.unit.dp
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.data.*
import com.cbtipul.app.ui.theme.Theme
import kotlinx.coroutines.launch
import kotlinx.coroutines.CancellationException

@Composable fun IntakeEditor(app:CbTipulApp,patient:String,hasSavedSummaries:Boolean?=null,onBusy:(Boolean)->Unit={},onDirty:(Boolean)->Unit){
 val owner=app.authRepository.currentUserId();val service=remember(app){IntakeService(app.authRepository.supabaseClient,app.aiConsentStore)};val scope=rememberCoroutineScope()
 var draft by remember(owner,patient){mutableStateOf(IntakeDocument())};var record by remember(owner,patient){mutableStateOf<IntakeRecord?>(null)};var loaded by remember(owner,patient){mutableStateOf(false)}
 var busy by remember{mutableStateOf(false)};var operation by remember{mutableStateOf("load")};var errorAction by remember{mutableStateOf("load")};var review by remember(owner,patient){mutableStateOf(false)};var error by remember{mutableStateOf<String?>(null)};var message by remember{mutableStateOf<String?>(null)};var conflict by remember{mutableStateOf(false)}
 var section by remember{mutableStateOf(intakeQuestions.first().section)};var sectionMenu by remember{mutableStateOf(false)};var open by remember{mutableStateOf(false)};var reload by remember{mutableStateOf(false)}
 var proposals by remember{mutableStateOf(emptyList<IntakeProposal>())};var reviewIds by remember(owner,patient){mutableStateOf(emptySet<String>())};var snapshot by remember{mutableStateOf(IntakeDocument())};var aiDone by remember{mutableStateOf(false)}
 val context=remember(owner,patient){java.util.concurrent.atomic.AtomicBoolean(true)}
 DisposableEffect(context){busy=false;proposals=emptyList();aiDone=false;review=false;onDispose{context.set(false)}}
 var jump by remember{mutableStateOf<String?>(null)}
 LaunchedEffect(busy){onBusy(busy)}
 val dirty=loaded&&draft!=(record?.document?:IntakeDocument());LaunchedEffect(dirty){onDirty(dirty)}
 val canWrite=Entitlements.state.collectAsState().value.canWrite
 fun run(action:String){if(busy)return;operation=action;errorAction=action;busy=true;error=null;message=null;scope.launch{try{val r=service.loadSave(action,patient,record?.revision,draft);if(context.get()&&owner==app.authRepository.currentUserId()){record=r;draft=r.document?:IntakeDocument();loaded=true;conflict=false;proposals=emptyList();aiDone=false;review=false;reviewIds=emptySet();if(action=="save")message="האינטייק נשמר"}}catch(e:Exception){if(context.get()&&e !is CancellationException){error=(e as? IntakeFailure)?.label?:IntakeFailure("failed").label;conflict=(e as? IntakeFailure)?.code=="revision_conflict"}}finally{if(context.get())busy=false}}}
 LaunchedEffect(owner,patient){loaded=false;run("load")}
 fun suggest(){
    if(hasSavedSummaries==false){message=IntakeFailure("saved_summaries_required").label;return}
    if(!loaded||busy)return
    operation="suggest";errorAction="suggest";busy=true;message=null;error=null;proposals=emptyList();aiDone=false;val d=draft;scope.launch{try{val p=service.suggestions(patient,d){context.get()&&owner==app.authRepository.currentUserId()};if(context.get()&&owner==app.authRepository.currentUserId()){snapshot=d;proposals=p;reviewIds=p.map{it.question_id}.toSet();aiDone=true;review=p.isNotEmpty();open=false}}catch(e:Exception){if(context.get()&&e !is CancellationException&&e !is com.cbtipul.app.model.ConsentDeclinedException)error=(e as? IntakeFailure)?.label?:IntakeFailure("failed").label}finally{if(context.get())busy=false}} }
 Column(verticalArrangement=Arrangement.spacedBy(16.dp),modifier=Modifier.fillMaxWidth()){
  Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.SpaceBetween){
   Text(if(dirty)"שינויים שלא נשמרו" else if(record?.revision!=null)"האינטייק מעודכן" else "אפשר לשמור גם חלק מהתשובות",style=MaterialTheme.typography.bodySmall,color=Theme.colors.textBody,modifier=Modifier.weight(1f))
   Button(onClick={run("save")},enabled=loaded&&!busy&&!conflict&&canWrite){Text(if(busy&&operation=="save")"שומר…" else "שמירת אינטייק")}
  }
  error?.let{
   Column(verticalArrangement=Arrangement.spacedBy(4.dp)){
    Text(it,color=Theme.colors.error,modifier=Modifier.semantics {liveRegion=LiveRegionMode.Polite})
    TextButton(onClick={when{conflict->{if(dirty)reload=true else run("load")};errorAction=="suggest"->suggest();errorAction=="save"->run("save");else->run("load")}},enabled=!busy){
     Text(if(conflict)"טעינת הגרסה העדכנית" else "ניסיון נוסף")
    }
   }
  }
  message?.let{Text(it,modifier=Modifier.semantics { liveRegion=LiveRegionMode.Polite },color=if(it=="האינטייק נשמר")Theme.colors.success else Theme.colors.textBody)}
  Column(verticalArrangement=Arrangement.spacedBy(4.dp)){
   OutlinedButton(onClick={suggest()},enabled=!busy&&canWrite,modifier=Modifier.fillMaxWidth().semantics {stateDescription=if(hasSavedSummaries==false)IntakeFailure("saved_summaries_required").label else ""},
    colors=ButtonDefaults.outlinedButtonColors(contentColor=if(hasSavedSummaries==false)Theme.colors.textBody else Theme.colors.gold)){
    if(busy&&operation=="suggest"){CircularProgressIndicator(Modifier.size(18.dp),strokeWidth=2.dp);Spacer(Modifier.width(8.dp))}
    Text(if(busy&&operation=="suggest")"מחפש הצעות בסיכומי המפגשים…" else "הציעו תשובות מסיכומי המפגשים")
   }
   if(busy&&operation=="suggest")Text("אפשר יהיה לבדוק כל הצעה לפני הוספתה.",style=MaterialTheme.typography.bodySmall,color=Theme.colors.textBody,modifier=Modifier.semantics {liveRegion=LiveRegionMode.Polite})
  }
  if(busy&&operation=="load")LinearProgressIndicator(Modifier.fillMaxWidth())
  if(loaded){
   Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)){
    FilterChip(selected=!open&&!review,onClick={open=false;review=false},label={Text("לפי נושא")})
    FilterChip(selected=open,onClick={open=true;review=false},label={Text("נושאים פתוחים")})
    if(aiDone&&reviewIds.isNotEmpty())FilterChip(selected=review,onClick={review=true;open=false},label={Text("הצעות (${proposals.size})")})
   }
   if(!open&&!review)Box{
    OutlinedButton(onClick={sectionMenu=true},modifier=Modifier.fillMaxWidth()){
     Text(section,modifier=Modifier.weight(1f),style=MaterialTheme.typography.titleMedium)
     Icon(Icons.Default.KeyboardArrowDown,contentDescription=null)
    }
    DropdownMenu(expanded=sectionMenu,onDismissRequest={sectionMenu=false}){
     intakeQuestions.map{it.section}.distinct().forEach{s->
      val count=proposals.count{p->intakeQuestions.any{it.id==p.question_id&&it.section==s}}
      DropdownMenuItem(text={Column{Text(s);if(count>0)Text("$count הצעות לבדיקה",style=MaterialTheme.typography.bodySmall)}},onClick={section=s;sectionMenu=false})
     }
    }
   }
   if(aiDone&&proposals.isEmpty())Text("אין הצעות נוספות לבדיקה",color=Theme.colors.textBody,modifier=Modifier.semantics {liveRegion=LiveRegionMode.Polite})
   if(review&&proposals.isNotEmpty())Text("בדקו והוסיפו לתשובות. לאחר הבדיקה, לחצו על שמירת אינטייק.",style=MaterialTheme.typography.bodySmall,color=Theme.colors.textBody)
   intakeQuestions.filter{if(review)it.id in reviewIds else if(open)draft.answer(it.id).status in listOf("unanswered","follow_up") else it.section==section}.forEach{q->key(q.id){val a=draft.answer(q.id);val focus=remember{FocusRequester()};LaunchedEffect(jump){if(jump==q.id){focus.requestFocus();jump=null}};var statusMenu by remember{mutableStateOf(false)}
    Column(verticalArrangement=Arrangement.spacedBy(12.dp),modifier=Modifier.fillMaxWidth().padding(vertical=8.dp)){
     Text(q.label,style=MaterialTheme.typography.titleMedium)
     OutlinedTextField(value=a.answer,onValueChange={if(it.length<=10000){draft=draft.copy(answers=draft.answers+(q.id to a.copy(answer=it)));message=null}},minLines=2,modifier=Modifier.fillMaxWidth().focusRequester(focus).semantics { contentDescription = q.label },enabled=!busy&&canWrite)
     Box{TextButton(onClick={statusMenu=true},enabled=!busy&&canWrite){Text("מצב: ${intakeStatuses[a.status].orEmpty()}");Icon(Icons.Default.KeyboardArrowDown,contentDescription=null)};DropdownMenu(expanded=statusMenu,onDismissRequest={statusMenu=false}){intakeStatuses.forEach{(s,l)->DropdownMenuItem(text={Text(l)},onClick={draft=draft.copy(answers=draft.answers+(q.id to a.copy(status=s)));statusMenu=false;message=null})}}}
     proposals.filter{it.question_id==q.id}.forEach{p->IntakeProposalRow(p,!busy&&canWrite,onSkip={proposals=proposals.filter{it!=p}}){text->try{draft=draft.apply(p,snapshot,text);proposals=proposals.filter{it!=p};message="ההצעה נוספה לתשובה. יש לשמור את האינטייק."}catch(e:Exception){error=(e as? IntakeFailure)?.label?:IntakeFailure("failed").label}}}
     HorizontalDivider()
    }
   }}
   HorizontalDivider()
   Text("שאלות שטרם נענו",style=MaterialTheme.typography.titleMedium)
   if(draft.unanswered().isEmpty())Text("כל השאלות הרלוונטיות נענו.")
   draft.unanswered().forEach{q->TextButton(onClick={section=q.section;review=false;open=false;jump=q.id},modifier=Modifier.fillMaxWidth()){Text(q.label,modifier=Modifier.fillMaxWidth())}}
  }
 }
 if(reload)AlertDialog(onDismissRequest={reload=false},title={Text("לטעון את הגרסה השמורה?")},text={Text("השינויים שלא נשמרו כאן יוחלפו רק לאחר שהטעינה תצליח.")},confirmButton={TextButton(onClick={reload=false;run("load")}){Text("טעינה מחדש")}},dismissButton={TextButton(onClick={reload=false}){Text("ביטול")}})
}
@Composable private fun IntakeProposalRow(p:IntakeProposal,enabled:Boolean,onSkip:()->Unit,apply:(String)->Unit){var expanded by remember(p){mutableStateOf(false)};var edit by remember(p){mutableStateOf(false)};var text by remember(p){mutableStateOf(p.text)}
 Surface(color=Theme.colors.goldGhost,shape=MaterialTheme.shapes.medium){Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){
 if(p.kind=="conflict")Text("נדרשת בדיקה — קיימת סתירה",style=MaterialTheme.typography.titleMedium,color=Theme.colors.error)
 Text(if(p.kind=="append")"תוספת מוצעת לתשובה" else if(p.kind=="conflict")"השוו לתשובה שלכם למעלה" else "תשובה מוצעת",style=MaterialTheme.typography.labelMedium,color=Theme.colors.textBody);Text(p.text,style=MaterialTheme.typography.bodyLarge)
 TextButton(onClick={expanded=!expanded},modifier=Modifier.semantics {stateDescription=if(expanded)"המקור מוצג" else "המקור מוסתר"}){Text("על סמך מה?")};if(expanded)Text(p.excerpt,style=MaterialTheme.typography.bodySmall)
 if(p.kind=="conflict")Text("יש לעיין ולערוך את התשובה ידנית.") else{if(edit)OutlinedTextField(value=text,onValueChange={if(it.length<=1500)text=it},label={Text("עריכת ההצעה לפני הוספה")},modifier=Modifier.fillMaxWidth());Button(onClick={apply(text)},enabled=enabled&&text.isNotBlank()){Text(if(p.kind=="append")"הוספה לתשובה" else "מילוי התשובה")};if(!edit)TextButton(onClick={edit=true},enabled=enabled){Text("עריכה לפני הוספה")}}
 TextButton(onClick=onSkip,enabled=enabled){Text("דילוג על ההצעה")}
 }}
}


@Composable
fun PatientIntakeDialog(app:CbTipulApp,patient:String,onDismiss:()->Unit){
 val owner=remember(patient){app.authRepository.currentUserId()}
 val session by app.authRepository.session.collectAsStateWithLifecycle(initialValue=AuthSession.Loading)
 LaunchedEffect(session){if(owner!=app.authRepository.currentUserId())onDismiss()}
 var dirty by remember(owner,patient){mutableStateOf(false)}
 var busy by remember(owner,patient){mutableStateOf(false)}
 var confirm by remember{mutableStateOf(false)}
 val close={if(!busy){if(dirty)confirm=true else onDismiss()}}
 Dialog(onDismissRequest=close,properties=DialogProperties(usePlatformDefaultWidth=false)){
  Surface(Modifier.fillMaxSize(),color=Theme.colors.base){
   Column(Modifier.fillMaxSize().padding(20.dp)){
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.SpaceBetween){
     Text("אינטייק",style=MaterialTheme.typography.titleLarge)
     TextButton(onClick=close,enabled=!busy){Text("סגירה")}
    }
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())){
     key(owner,patient){IntakeEditor(app,patient,hasSavedSummaries=if(app.patientRepository.hasConfirmedEmptySessionHistory(patient)) false else null,onBusy={busy=it},onDirty={dirty=it})}
    }
   }
  }
 }
 if(confirm)AlertDialog(onDismissRequest={confirm=false},title={Text("לוותר על השינויים?")},text={Text("השינויים באינטייק לא נשמרו.")},confirmButton={TextButton(onClick=onDismiss){Text("ויתור על השינויים")}},dismissButton={TextButton(onClick={confirm=false}){Text("המשך עריכה")}})
}
