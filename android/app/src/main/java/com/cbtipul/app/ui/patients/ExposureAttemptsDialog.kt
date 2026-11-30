package com.cbtipul.app.ui.patients

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.cbtipul.app.auth.AuthSession
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.data.*
import com.cbtipul.app.ui.diary.DiaryFeelingsEditor
import com.cbtipul.app.ui.diary.DiaryThinkingErrorPicker
import com.cbtipul.app.ui.theme.Theme
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import java.util.UUID

private data class PracticeDraft(val situation:PracticeSituation,val before:PracticeBefore,val after:PracticeAfter)
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun ExposureAttemptsDialog(app:CbTipulApp,patientId:String?,review:Boolean=false,stagePreview:PracticeRecord?=null,stagePart:String="before",onStageSave:((PracticeRecord)->Unit)?=null,onDismiss:()->Unit){
 val owner=remember{app.authRepository.currentUserId()};val session by app.authRepository.session.collectAsStateWithLifecycle(initialValue=AuthSession.Loading);val entitlement by Entitlements.state.collectAsStateWithLifecycle();val scope=rememberCoroutineScope();val service=remember{PracticeService(app.authRepository.supabaseClient)};val active=remember{java.util.concurrent.atomic.AtomicBoolean(true)}
 DisposableEffect(Unit){onDispose{active.set(false)}}
 var rows by remember{mutableStateOf<List<PracticeRecord>>(emptyList())};var record by remember{mutableStateOf<PracticeRecord?>(null)};var id by remember{mutableStateOf<String?>(null)};var part by remember{mutableStateOf("situation")}
 var situation by remember{mutableStateOf(PracticeSituation())};var before by remember{mutableStateOf(PracticeBefore())};var after by remember{mutableStateOf(PracticeAfter())};var feelings by remember{mutableStateOf<List<DiaryFeelingDraft>>(emptyList())}
 var loadingRecord by remember{mutableStateOf(false)};var busy by remember{mutableStateOf(false)};var editing by remember{mutableStateOf(false)};var blocked by remember{mutableStateOf(false)};var denied by remember{mutableStateOf(false)};var uncertain by remember{mutableStateOf(false)};var error by remember{mutableStateOf<String?>(null)};var picker by remember{mutableStateOf(false)};var options by remember{mutableStateOf<List<PracticeOption>>(emptyList())};var confirm by remember{mutableStateOf<String?>(null)};var dateDialog by remember{mutableStateOf(false)};var backup by remember{mutableStateOf<PracticeDraft?>(null)}
 val preview=com.cbtipul.app.BuildConfig.DEBUG&&review
 val write=preview||if(patientId==null)entitlement.canPatientWrite else entitlement.canWrite&&entitlement.role==AppRole.Therapist
 val dirty=editing&&when(part){"situation"->situation!=(record?.situation?:PracticeSituation());"before"->before!=(record?.before?:PracticeBefore());else->after!=(record?.after?:PracticeAfter())}
 val dateValue=if(part=="before")before.date else if(part=="after")after.date else null
 val validDate=dateValue==null||runCatching{java.time.LocalDate.parse(dateValue).toString()==dateValue}.getOrDefault(false)
 fun accept(r:PracticeRecord){loadingRecord=false;record=r;id=r.id;situation=r.situation;before=r.before?:PracticeBefore();after=r.after?:PracticeAfter();feelings=before.feelings.map{DiaryFeelingDraft(it)};editing=false;picker=false;uncertain=false;blocked=false;rows=(rows.filter{it.id!=r.id}+r).sortedByDescending{it.created_at}}
 fun run(action:String){
 if(preview){val sample=stagePreview?:PracticeRecord("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","11111111-1111-4111-8111-111111111111","2026-11-29T10:00:00Z","2026-11-29T10:00:00Z",PracticeSituation("לשאול שאלה קצרה בקבוצה — דוגמה"),PracticeBefore(automatic_thoughts=listOf("אולי לא יבינו את השאלה שלי"),feelings=listOf(DiaryFeeling("חשש",0)),alternative_thoughts=listOf("מותר לשאול גם אם הניסוח אינו מושלם"),rational_response="אפשר לעצור ולנסח שוב",behavioral_goal="לשאול שאלה אחת"),null,"s","b",null)
 if(action=="list")rows=listOf(sample) else if(action=="load"){accept(sample);part=if(stagePreview==null)"before" else stagePart;if(stagePreview!=null)editing=true}else if(action.startsWith("save_")){accept(sample.copy(id=id?:sample.id,situation=situation,before=if(part=="before")before else record?.before,after=if(part=="after")after else record?.after,before_revision=if(part=="before")"b2" else record?.before_revision,after_revision=if(part=="after")"a2" else record?.after_revision));record?.let{onStageSave?.invoke(it)}};return}
 if(busy)return;busy=true;error=null;scope.launch{try{
  if(action in listOf("list","access","check")){val result=service.list(patientId);if(!active.get()||owner!=app.authRepository.currentUserId())return@launch;denied=false;if(action=="check"&&id!=null){if(result.any{it.id.equals(id,true)}){val r=service.record(patientId,id!!);if(!active.get()||owner!=app.authRepository.currentUserId())return@launch;backup=PracticeDraft(situation,before,after);accept(r)}else{uncertain=false;error="הניסיון לא נמצא בשרת. אפשר לשמור שוב."}}else rows=result;return@launch}
  if(action=="options"){val result=service.options(patientId);if(active.get()&&owner==app.authRepository.currentUserId())options=result;return@launch}
  val attempt=id?:return@launch;if(action.startsWith("save_")&&!write)throw PracticeFailure("access")
  val wasNew=record==null;val revision=when(part){"situation"->record?.situation_revision;"before"->record?.before_revision;else->record?.after_revision};val document=when(part){"situation"->PracticeContract.json.encodeToJsonElement(situation);"before"->PracticeContract.json.encodeToJsonElement(before);else->PracticeContract.json.encodeToJsonElement(after)}
  val result=service.record(patientId,attempt,action,revision,document);if(!active.get()||owner!=app.authRepository.currentUserId())return@launch;accept(result);denied=false
  if(action=="load"&&wasNew){part=if(result.before!=null)"before" else if(result.after!=null)"after" else "before";editing=result.before==null&&result.after==null&&write}
  if(action=="save_situation"&&wasNew){part="before";editing=true}
 }catch(e:CancellationException){throw e}catch(e:Exception){if(active.get()&&owner==app.authRepository.currentUserId()){when((e as? PracticeFailure)?.code){"revision_conflict"->{blocked=true;error="הטופס השתנה במכשיר אחר. השינויים נשארו כאן."};"hierarchy_changed"->{blocked=true;picker=true;options=emptyList();error="המדרג השתנה. יש לרענן ולבחור את המצב מחדש."};"access"->{blocked=true;denied=true;error="אין כרגע גישה לחשיפות. אפשר לבדוק שוב."};else->{if(action=="save_situation"&&record==null)uncertain=true;error="לא ניתן לאשר שהפעולה הושלמה. השינויים נשארו כאן."}}}}finally{if(active.get()&&owner==app.authRepository.currentUserId())busy=false}}}
 fun perform(action:String){when(action){"close"->onDismiss();"reload"->{backup=PracticeDraft(situation,before,after);run("load");return};"new"->{loadingRecord=false;id=UUID.randomUUID().toString();record=null;situation=PracticeSituation();before=PracticeBefore();after=PracticeAfter();part="situation";editing=true;backup=null};"history"->{id=null;editing=false;backup=null;run("list")};else->{situation=record?.situation?:PracticeSituation();before=record?.before?:PracticeBefore();after=record?.after?:PracticeAfter();if(action=="cancel"){editing=false;if(record==null)id=null}else{part=action;editing=when(action){"before"->record?.before==null;"after"->record?.after==null;else->false}}}};feelings=before.feelings.map{DiaryFeelingDraft(it)};uncertain=false;blocked=false;error=null}
 fun ask(action:String){if(dirty||uncertain)confirm=action else perform(action)}
 LaunchedEffect(Unit){run(if(stagePreview==null)"list" else "load")};LaunchedEffect(session){if(app.authRepository.currentUserId()!=owner)onDismiss()}
 androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_RESUME){if(patientId==null&&!busy)run("access")}
 Dialog(onDismissRequest={if(!busy)ask("close")},properties=DialogProperties(usePlatformDefaultWidth=false,dismissOnClickOutside=false,decorFitsSystemWindows=false)){
 val dialogView=androidx.compose.ui.platform.LocalView.current
 SideEffect{(dialogView.parent as? androidx.compose.ui.window.DialogWindowProvider)?.window?.let{window->if(android.os.Build.VERSION.SDK_INT>=30){val attributes=window.attributes;attributes.setFitInsetsTypes(0);window.attributes=attributes}}}
 CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl){Scaffold(modifier=Modifier.fillMaxSize().safeDrawingPadding(),containerColor=Theme.colors.base,topBar={TopAppBar(title={Text("חשיפות")},navigationIcon={TextButton(onClick={ask("close")},enabled=!busy){Text("סגירה")}},actions={if(id!=null&&stagePreview==null)TextButton(onClick={ask("history")},enabled=!busy){Text("היסטוריה")};if(write&&!denied&&stagePreview==null)TextButton(onClick={ask("new")},enabled=!busy){Text("ניסיון חדש")}})}){padding->
 LazyColumn(Modifier.fillMaxSize().padding(padding).imePadding(),contentPadding=PaddingValues(start=20.dp,end=20.dp,top=20.dp,bottom=64.dp),verticalArrangement=Arrangement.spacedBy(20.dp)){
 item{if(busy)LinearProgressIndicator(Modifier.fillMaxWidth());error?.let{Text(it,color=Theme.colors.error);TextButton(enabled=!busy,onClick={if(uncertain)run("check") else if(picker)run("options") else if(blocked&&id!=null)ask("reload") else run(if(id==null)"list" else "load")}){Text(if(uncertain)"בדיקת השמירה" else "ניסיון נוסף")}};if(backup!=null&&!denied)TextButton(onClick={backup?.let{situation=it.situation;before=it.before;after=it.after;feelings=before.feelings.map{f->DiaryFeelingDraft(f)};editing=true;backup=null}}){Text("חזרה לשינויים שלי")}}
 if(!denied){if(id==null){if(rows.isEmpty()&&!busy)item{Text("אין עדיין ניסיונות. כל חזרה נשמרת בנפרד.")};rows.forEach{r->item(key=r.id){OutlinedCard(onClick={id=r.id;record=null;loadingRecord=true;run("load")},enabled=!busy,modifier=Modifier.fillMaxWidth()){Column(Modifier.padding(16.dp)){Text(r.situation.text.ifBlank{"חשיפה ללא תיאור"},style=MaterialTheme.typography.titleMedium);Text(r.created_at.take(10));Text("לפני: ${if(r.before_revision==null)"טרם מולא" else "נשמר"} · אחרי: ${if(r.after_revision==null)"טרם מולא" else "נשמר"}")}}}}}else if(!loadingRecord){
 item{record?.let{Text(it.situation.text,style=MaterialTheme.typography.titleLarge);Row{listOf("situation" to "המצב","before" to "לפני","after" to "אחרי").forEach{(p,label)->FilterChip(selected=part==p,onClick={ask(p)},label={Text(label)},enabled=!busy)}}};if(write)TextButton(enabled=!busy,onClick={if(editing)ask("cancel")else editing=true}){Text(if(editing)"ביטול עריכה" else "עריכה")}}
 if(part=="situation")item{PracticeSection("המצב"){if(editing){Row{TextButton(enabled=!busy,onClick={situation=situation.copy(hierarchy_item_id=null);picker=false;blocked=false}){Text("כתיבה חופשית")};TextButton(enabled=!busy,onClick={picker=true;run("options")}){Text("בחירה ממדרג חשיפות")}};if(situation.hierarchy_item_id!=null)Text("מקושר למדרג · כתיבה חופשית מסירה את הקישור.");if(picker)options.forEach{o->TextButton(enabled=!busy,onClick={situation=PracticeSituation(o.situation,o.id);picker=false;blocked=false}){Text(o.situation)}}};PracticeText("תיאור המצב",situation.text,editing,!busy){situation=situation.copy(text=it)}}}
 else{
 item{PracticeSection("תאריך"){if(editing){TextButton(enabled=!busy,onClick={dateDialog=true}){Text(dateValue?:"בחירת תאריך")};if(dateValue!=null)TextButton(enabled=!busy,onClick={if(part=="before")before=before.copy(date=null)else after=after.copy(date=null)}){Text("ללא תאריך")}}else Text(dateValue?:"לא צוין")}}

 if(part=="before"){
 item{PracticeSection("מחשבות אוטומטיות"){PracticeStrings(before.automatic_thoughts,editing,!busy){before=before.copy(automatic_thoughts=it)}}}
 item{PracticeSection("רגשות"){if(editing)DiaryFeelingsEditor(feelings,false){if(!busy){feelings=it;before=before.copy(feelings=it.map{f->DiaryFeeling(f.name,f.intensity?:80)})}}else before.feelings.forEach{Text("${it.name} · ${it.intensity}%")}}}
 item{PracticeSection("טעויות חשיבה"){if(editing)DiaryThinkingErrorPicker(ThinkingError.entries.filter{it.code in before.thinking_errors}){if(!busy)before=before.copy(thinking_errors=it.map{e->e.code})}else before.thinking_errors.forEach{c->Text(ThinkingError.entries.find{it.code==c}?.let{stringResource(it.title)}?:c)}}}
 item{PracticeSection("מחשבות חלופיות"){if(before.automatic_thoughts.isNotEmpty()){Text("המחשבות האוטומטיות",style=MaterialTheme.typography.labelLarge);before.automatic_thoughts.forEach{Text(it)}};PracticeStrings(before.alternative_thoughts,editing,!busy){before=before.copy(alternative_thoughts=it)};var help by remember{mutableStateOf(false)};TextButton(onClick={help=!help}){Text("שאלות לעזרה")};if(help)Text(practiceHelp)}}
 item{PracticeSection("תגובה רציונלית"){PracticeText("תגובה רציונלית",before.rational_response,editing,!busy){before=before.copy(rational_response=it)}}}
 item{PracticeSection("מטרה התנהגותית"){PracticeText("מטרה התנהגותית",before.behavioral_goal,editing,!busy){before=before.copy(behavioral_goal=it)}}}
 }else{
 record?.before?.let{saved->item{PracticeSection("לעיון: לפני החשיפה"){Text(saved.behavioral_goal);saved.automatic_thoughts.forEach{Text(it)};Text(saved.rational_response)}}}
 item{PracticeSection("אילו מטרות הושגו?"){PracticeText("אילו מטרות הושגו?",after.goals_achieved,editing,!busy){after=after.copy(goals_achieved=it)}}}
 item{PracticeSection("הציפיות מול המציאות"){PracticeText("מה קרה לעומת הציפיות?",after.predictions_observed,editing,!busy){after=after.copy(predictions_observed=it)}}}
 item{PracticeSection("ההבניה הקוגניטיבית"){PracticeText("כיצד עזרה ההבניה?",after.reframing_help,editing,!busy){after=after.copy(reframing_help=it)}}}
 item{PracticeSection("מחשבות בלתי צפויות"){PracticeText("אילו מחשבות עלו וכיצד הגבת?",after.unexpected_thoughts_and_response,editing,!busy){after=after.copy(unexpected_thoughts_and_response=it)}}}
 item{PracticeSection("מה למדתי?"){PracticeText("מה למדתי?",after.lessons_learned,editing,!busy){after=after.copy(lessons_learned=it)}}}
 }}
 if(editing)item{Button(onClick={run("save_"+part)},enabled=!busy&&!blocked&&!uncertain&&write&&validDate,modifier=Modifier.fillMaxWidth()){Text("שמירת "+when(part){"situation"->"המצב";"before"->"לפני";else->"אחרי"})}}
 }}
 }}}}
 if(dateDialog){val dateState=rememberDatePickerState(initialSelectedDateMillis=dateValue?.let{runCatching{java.time.LocalDate.parse(it).atStartOfDay(java.time.ZoneOffset.UTC).toInstant().toEpochMilli()}.getOrNull()});DatePickerDialog(onDismissRequest={dateDialog=false},confirmButton={TextButton(enabled=dateState.selectedDateMillis!=null,onClick={val d=java.time.Instant.ofEpochMilli(dateState.selectedDateMillis!!).atZone(java.time.ZoneOffset.UTC).toLocalDate().toString();if(part=="before")before=before.copy(date=d)else after=after.copy(date=d);dateDialog=false}){Text("אישור")}},dismissButton={TextButton(onClick={dateDialog=false}){Text("ביטול")}}){DatePicker(state=dateState)}}
 if(confirm!=null)AlertDialog(onDismissRequest={confirm=null},title={Text("יש שינויים שלא נשמרו")},text={Text("לצאת בלי לשמור את השינויים?")},confirmButton={TextButton(onClick={val action=confirm!!;confirm=null;perform(action)}){Text("המשך")}},dismissButton={TextButton(onClick={confirm=null}){Text("ביטול")}})
}
@Composable private fun PracticeSection(title:String,content:@Composable ColumnScope.()->Unit){Column(Modifier.fillMaxWidth(),verticalArrangement=Arrangement.spacedBy(12.dp)){Text(title,style=MaterialTheme.typography.titleMedium,color=Theme.colors.textBright);content();HorizontalDivider()}}
@Composable private fun PracticeText(label:String,value:String,editing:Boolean,enabled:Boolean,change:(String)->Unit){if(editing)OutlinedTextField(value=value,onValueChange=change,label={Text(label)},minLines=2,enabled=enabled,modifier=Modifier.fillMaxWidth())else SelectionContainer{Text(value.ifEmpty{"טרם מולא"},style=MaterialTheme.typography.bodyLarge)}}
@Composable private fun PracticeStrings(values:List<String>,editing:Boolean,enabled:Boolean,change:(List<String>)->Unit){values.forEachIndexed{i,v->PracticeText("מחשבה ${i+1}",v,editing,enabled){t->change(values.mapIndexed{j,x->if(i==j)t else x})};if(editing)TextButton(enabled=enabled,onClick={change(values.filterIndexed{j,_->i!=j})}){Text("הסרה")}};if(editing)TextButton(enabled=enabled,onClick={change(values+"")}){Text("הוספה")}}
private const val practiceHelp="מה הן הראיות שיש לי?\nהאם אני בטוח/ה במאה אחוז?\nהאם קיים הסבר אחר אפשרי?\nהאם אני מחזיק/ה בכדור בדולח?\nמה הדבר הכי גרוע שעלול לקרות, ועד כמה זה גרוע?\nהאם יש נקודת השקפה אחרת?\nהאם הדבר בהכרח יוביל לתוצאה שציפיתי לה?"
