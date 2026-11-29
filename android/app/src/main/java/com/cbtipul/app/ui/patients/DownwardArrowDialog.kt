package com.cbtipul.app.ui.patients

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.auth.AuthSession
import com.cbtipul.app.data.*
import com.cbtipul.app.ui.theme.Theme
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

@Composable
fun DownwardArrowDialog(app:CbTipulApp,patientId:String,onDismiss:()->Unit){
 val owner=remember(patientId){app.authRepository.currentUserId()};val session by app.authRepository.session.collectAsStateWithLifecycle(initialValue=AuthSession.Loading)
 val entitlement by Entitlements.state.collectAsStateWithLifecycle();val canWrite=entitlement.canWrite&&entitlement.role==AppRole.Therapist
 val scope=rememberCoroutineScope();val service=remember{DownwardArrowService(app.authRepository.supabaseClient)}
 var rows by remember(owner,patientId){mutableStateOf(emptyList<ArrowMetadata>())};var loaded by remember{mutableStateOf(false)}
 var id by remember(owner,patientId){mutableStateOf<String?>(null)};var record by remember{mutableStateOf<ArrowRecord?>(null)}
 var draft by remember{mutableStateOf(ArrowDocument())};var backup by remember{mutableStateOf<ArrowDocument?>(null)}
 var editing by remember{mutableStateOf(false)};var busy by remember{mutableStateOf(false)};var conflict by remember{mutableStateOf(false)};var uncertain by remember{mutableStateOf(false)}
 var error by remember{mutableStateOf<String?>(null)};var pending by remember{mutableStateOf<String?>(null)};var reload by remember{mutableStateOf(false)};var copy by remember{mutableStateOf<String?>(null)}
 val dirty=editing&&draft!=(record?.document?:ArrowDocument());val colors=Theme.colors
 fun create(){id=UUID.randomUUID().toString();record=null;draft=ArrowDocument();editing=true;conflict=false;uncertain=false;error=null;backup=null}
 fun accept(value:ArrowRecord){record=value;id=value.id;draft=value.document;editing=false;conflict=false;uncertain=false;rows=(rows.filterNot{it.id==value.id}+ArrowMetadata(value.id,value.created_at)).sortedByDescending{it.created_at}}
 fun run(action:String){
  if(busy||action=="save"&&(!canWrite||!draft.valid()||uncertain||conflict))return
  busy=true;error=null;val selected=id;val first=record==null;val submitted=draft;val revision=record?.revision
  scope.launch {try {
   if(action=="list"){
    val items=service.list(patientId);if(owner!=app.authRepository.currentUserId())return@launch;rows=items;loaded=true
    if(items.size==1){val value=service.record("load",patientId,items[0].id);if(owner==app.authRepository.currentUserId())accept(value)}else if(items.isEmpty()&&canWrite)create()
   }else if(selected!=null){
    if(action=="check"){
     val items=service.list(patientId);if(owner!=app.authRepository.currentUserId())return@launch
     if(items.none{it.id.equals(selected,true)}){uncertain=false;error="הדף לא נמצא בשרת. אפשר לנסות לשמור שוב."}
     else {val value=service.record("load",patientId,selected);if(owner!=app.authRepository.currentUserId())return@launch;if(value.document==draft)accept(value)else{uncertain=false;conflict=true;error="נמצאה גרסה שמורה. יש לטעון אותה לפני שמירה. השינויים שלך נשארו כאן."}}
    }else {val value=service.record(action,patientId,selected,revision,if(action=="save")submitted else null);if(owner==app.authRepository.currentUserId())accept(value)}
   }
  }catch(e:CancellationException){throw e}catch(e:Exception){if(owner==app.authRepository.currentUserId()){conflict=(e as? ConceptFailure)?.kind==ConceptFailure.Kind.Conflict;if(action=="save"&&first&&!conflict&&(e as? ConceptFailure)?.kind!=ConceptFailure.Kind.Access)uncertain=true;error=if(conflict)"הדף השתנה במכשיר אחר. השינויים שלך נשארו כאן." else if((e as? ConceptFailure)?.kind==ConceptFailure.Kind.Access)"אין הרשאה לפעולה זו." else "לא הצלחנו להשלים את הפעולה. השינויים שלך נשארו כאן."}}finally{if(owner==app.authRepository.currentUserId())busy=false}}
 }
 fun leave(action:String){if(!dirty&&!uncertain){backup=null;error=null};if(dirty||uncertain)pending=action else when(action){"close"->onDismiss();"new"->create();"cancel"->{if(record!=null){draft=record!!.document;editing=false}else{id=null;editing=false}};else->{id=null;editing=false}}}
 LaunchedEffect(owner,patientId){run("list")};LaunchedEffect(session){if(owner!=app.authRepository.currentUserId()){draft=ArrowDocument();record=null;onDismiss()}}
 if(copy!=null){ConceptualizationDialog(app,patientId,initialCoreBelief=copy,onDismiss={copy=null});return}
 CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl){
 Dialog(onDismissRequest={if(!busy)leave("close")},properties=DialogProperties(usePlatformDefaultWidth=false,dismissOnClickOutside=false)){
  Surface(Modifier.fillMaxSize(),color=colors.base){Column(Modifier.safeDrawingPadding().padding(16.dp)){
   Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween){Text("חץ אנכי",style=MaterialTheme.typography.titleLarge,color=colors.textBright);TextButton(enabled=!busy,onClick={leave("close")}){Text("סגירה")}}
   if(busy)LinearProgressIndicator(Modifier.fillMaxWidth())
   Column(Modifier.weight(1f).verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(16.dp)){
    Row{if(id!=null)TextButton(enabled=!busy,onClick={leave("list")}){Text("כל הדפים")};if(canWrite)TextButton(enabled=!busy,onClick={leave("new")}){Text("דף חדש")}}
    error?.let{Text(it,color=colors.error);TextButton(enabled=!busy,onClick={if(uncertain)run("check")else if(conflict)reload=true else run(if(id==null)"list" else if(editing)"save" else "load")}){Text(if(uncertain)"בדיקת השמירה"else if(conflict)"טעינת הגרסה העדכנית"else "ניסיון נוסף")}}
    backup?.let{value->TextButton(onClick={draft=value;backup=null;editing=true},enabled=!busy){Text("חזרה לשינויים שלי")}}
    if(id==null&&loaded){rows.forEach{row->OutlinedButton(enabled=!busy,onClick={id=row.id;record=null;draft=ArrowDocument();run("load")},modifier=Modifier.fillMaxWidth()){Text("חץ אנכי · ${row.created_at.take(10)}")}};if(rows.isEmpty())Text("אין עדיין דפים שמורים.",color=colors.textBody)}
    if(id!=null){
     record?.let{Text(it.created_at.take(10),style=MaterialTheme.typography.bodySmall,color=colors.textBody)}
     if(editing)TextButton(enabled=!busy,onClick={leave("cancel")}){Text("ביטול עריכה")}else if(canWrite&&record!=null)Button(onClick={editing=true}){Text("עריכה")}
     Text("אירוע",style=MaterialTheme.typography.titleMedium,color=colors.textBright)
     if(editing)OutlinedTextField(value=draft.event,onValueChange={draft=draft.copy(event=it)},label={Text("אירוע")},modifier=Modifier.fillMaxWidth(),enabled=!busy,minLines=3)else SelectionContainer{Text(draft.event.ifEmpty{"לא צוין אירוע"},color=colors.textBody)}
     draft.steps.forEachIndexed{i,step->
      HorizontalDivider()
      if(editing){OutlinedTextField(value=step.question,onValueChange={value->draft=draft.copy(steps=draft.steps.mapIndexed{j,s->if(j==i)s.copy(question=value)else s})},label={Text("שאלה ${i+1}")},modifier=Modifier.fillMaxWidth(),enabled=!busy,minLines=2);OutlinedTextField(value=step.answer,onValueChange={value->draft=draft.copy(steps=draft.steps.mapIndexed{j,s->if(j==i)s.copy(answer=value)else s})},label={Text("תשובה ${i+1}")},modifier=Modifier.fillMaxWidth(),enabled=!busy,minLines=3)}
      else{Text(step.question,style=MaterialTheme.typography.titleMedium,color=colors.textBright);SelectionContainer{Text(step.answer.ifEmpty{"טרם נכתבה תשובה"},color=colors.textBody)}}
     }
     if(editing)TextButton(enabled=!busy&&draft.steps.size<50,onClick={draft=draft.copy(steps=draft.steps+ArrowStep())}){Text("הוספת שאלה")}
     HorizontalDivider();Text("אמונת יסוד",style=MaterialTheme.typography.titleMedium,color=colors.textBright)
     if(editing)OutlinedTextField(value=draft.core_belief?:"",onValueChange={draft=draft.copy(core_belief=it.ifEmpty{null})},label={Text("אמונת יסוד")},modifier=Modifier.fillMaxWidth(),enabled=!busy,minLines=2)else SelectionContainer{Text(draft.core_belief?.takeIf{it.isNotEmpty()}?:"טרם נוסחה אמונת יסוד",color=colors.textBody)}
     if(editing&&!draft.valid())Text("יש למלא כל שאלה. מגבלות האורך: אירוע 10,000, שאלה 1,000, תשובה 3,000 ואמונת יסוד 500 תווים.",color=colors.error)
     if(editing)Button(enabled=!busy&&canWrite&&draft.valid()&&!conflict&&!uncertain,onClick={run("save")}){Text("שמירה")}
     else if(!record?.document?.core_belief.isNullOrBlank()&&canWrite)OutlinedButton(onClick={copy=record!!.document.core_belief!!.trim()}){Text("הוספה להמשגה")}
    }
   }
  }}
 }
 if(pending!=null)AlertDialog(onDismissRequest={pending=null},title={Text("לצאת מהטיוטה?")},text={Text("יש שינויים שלא נשמרו או שמירה שלא אושרה.")},confirmButton={TextButton(onClick={val action=pending;pending=null;uncertain=false;error=null;conflict=false;backup=null;when(action){"close"->onDismiss();"new"->create();"cancel"->{if(record!=null){draft=record!!.document;editing=false}else{id=null;editing=false}};else->{id=null;editing=false}}}){Text("יציאה מהטיוטה")}},dismissButton={TextButton(onClick={pending=null}){Text("המשך עריכה")}})
 if(reload)AlertDialog(onDismissRequest={reload=false},title={Text("טעינת הגרסה העדכנית")},text={Text("השינויים שלך יישמרו כעותק כאן.")},confirmButton={TextButton(onClick={reload=false;backup=draft;run("load")}){Text("טעינה ושמירת עותק")}},dismissButton={TextButton(onClick={reload=false}){Text("ביטול")}})
 }
}
