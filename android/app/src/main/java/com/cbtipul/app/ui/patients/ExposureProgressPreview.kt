package com.cbtipul.app.ui.patients
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.BuildConfig
import com.cbtipul.app.data.*
import com.cbtipul.app.ui.theme.Theme
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun ExposureProgressPreview(app:CbTipulApp,patientMode:Boolean=false,state:String="practices",stageId:String?=null){
 if(!BuildConfig.DEBUG)return
 var data by remember{mutableStateOf(ExposureProgress.fixture(state))};var selected by remember{mutableStateOf(stageId)};var choosing by remember{mutableStateOf(false)};var form by remember{mutableStateOf<String?>(null)};var undo by remember{mutableStateOf<Pair<String,String>?>(null)};var dates by remember{mutableStateOf(false)};var adding by remember{mutableStateOf(false)};var title by remember{mutableStateOf("")}
 val stage=data.stages.find{it.id==(selected?:data.current)}
 fun update(s:ExposureStage){data=data.copy(stages=data.stages.map{if(it.id==s.id)s else it})}
 CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl){Scaffold(containerColor=Theme.colors.base,topBar={TopAppBar(title={Text("תרגולי חשיפה")})}){padding->LazyColumn(Modifier.fillMaxSize().padding(padding),contentPadding=PaddingValues(20.dp),verticalArrangement=Arrangement.spacedBy(20.dp)){
 item{Text("תצוגת בדיקה · נתונים לדוגמה בלבד",style=MaterialTheme.typography.labelMedium,color=Theme.colors.textBody)}
 if(!patientMode&&data.stages.isNotEmpty())item{OutlinedButton(onClick={choosing=true}){Text("בחירת שלב נוכחי")}}
 if(stage==null)item{Card(colors=CardDefaults.cardColors(containerColor=Theme.colors.surface)){Column(Modifier.padding(22.dp),verticalArrangement=Arrangement.spacedBy(16.dp)){Text(if(selected!=null)"השלב אינו זמין במדרג" else if(patientMode)"עדיין לא הוגדר תרגול חשיפה" else if(data.stages.isEmpty())"כאן מתחילים את מדרג החשיפות" else "בחרו שלב להתחיל ממנו",style=MaterialTheme.typography.titleLarge);if(selected!=null)TextButton(onClick={selected=null}){Text("חזרה לשלב הנוכחי")};if(!patientMode&&data.stages.isEmpty())Button(onClick={adding=true}){Text("יצירת מדרג חשיפות")}}}}
 else item{Card(colors=CardDefaults.cardColors(containerColor=Theme.colors.surface),border=BorderStroke(2.dp,if(stage.id==data.current)MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant)){Column(Modifier.fillMaxWidth().padding(22.dp),verticalArrangement=Arrangement.spacedBy(18.dp)){
 Text("${if(stage.id==data.current)"השלב הנוכחי" else "שלב במדרג"} · ${data.stages.indexOf(stage)+1} מתוך ${data.stages.size}",style=MaterialTheme.typography.labelLarge,color=MaterialTheme.colorScheme.primary)
 Text(stage.item.situation,style=MaterialTheme.typography.headlineSmall)
 Text("רמת קושי · ${stage.item.difficulty?.let{"$it%"}?:"טרם דורג"}",style=MaterialTheme.typography.bodyMedium,color=Theme.colors.textBody)
 HorizontalDivider();Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween){ProgressFact("לפני החשיפה",if(stage.beforeSubmitted)"מולא" else if(stage.before==null)"טרם מולא" else "טיוטה");ProgressFact("תרגולים","${stage.practices.size}");ProgressFact("אחרי החשיפה",if(stage.afterSubmitted)"מולא" else if(stage.after==null)"טרם מולא" else "טיוטה")};HorizontalDivider()
 if(!stage.beforeSubmitted)Button(onClick={form="before"},modifier=Modifier.fillMaxWidth()){Text("מילוי לפני החשיפה")}else{Button(onClick={val id=UUID.randomUUID().toString();data=data.log(stage.id,id,java.time.LocalDate.now().toString());undo=stage.id to id},enabled=!patientMode||stage.id==data.current,modifier=Modifier.fillMaxWidth()){Text("סימון תרגול נוסף")};TextButton(onClick={form="before"}){Text("עריכת לפני החשיפה")}}
 if(stage.practices.isNotEmpty()||stage.after!=null)OutlinedButton(onClick={form="after"}){Text(if(stage.after==null)"מילוי אחרי החשיפה" else "עריכת אחרי החשיפה")}
 if(stage.before!=null&&!stage.beforeSubmitted)TextButton(onClick={update(stage.copy(beforeSubmitted=true))}){Text("סיום מילוי לפני החשיפה")}
 if(stage.after!=null&&!stage.afterSubmitted)TextButton(onClick={update(stage.copy(afterSubmitted=true))}){Text("סיום מילוי אחרי החשיפה")}
 undo?.takeIf{it.first==stage.id}?.let{u->Text("התרגול נוסף בתצוגת הבדיקה",style=MaterialTheme.typography.bodySmall);TextButton(onClick={data=data.undo(u.first,u.second);undo=null}){Text("ביטול")}}
 if(stage.practices.isNotEmpty()){TextButton(onClick={dates=!dates}){Text("מועדי התרגול")};if(dates)stage.practices.forEach{Text(it.practicedAt)}}
 if(selected!=null&&stage.id!=data.current)TextButton(onClick={selected=null}){Text("חזרה לשלב הנוכחי")}
 }}}
 item{Text("כל שלבי המדרג",style=MaterialTheme.typography.titleLarge)}
 itemsIndexed(data.stages,key={_,s->s.id}){i,s->Card(onClick={selected=s.id;dates=false},colors=CardDefaults.cardColors(containerColor=if(s.id==data.current)MaterialTheme.colorScheme.primary.copy(alpha=.07f) else Theme.colors.surface),modifier=Modifier.fillMaxWidth()){Row(Modifier.padding(16.dp),horizontalArrangement=Arrangement.spacedBy(12.dp)){Text("${i+1}",style=MaterialTheme.typography.titleLarge);Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(7.dp)){Text(s.item.situation,style=MaterialTheme.typography.titleMedium);if(s.id==data.current)Text("השלב הנוכחי",color=MaterialTheme.colorScheme.primary,style=MaterialTheme.typography.labelMedium);Text("${s.practices.size} תרגולים · לפני ${if(s.beforeSubmitted)"מולא" else if(s.before!=null)"טיוטה" else "טרם מולא"} · אחרי ${if(s.afterSubmitted)"מולא" else if(s.after!=null)"טיוטה" else "טרם מולא"}",style=MaterialTheme.typography.bodySmall)};Text(s.item.difficulty?.let{"$it%"}?:"טרם דורג",style=MaterialTheme.typography.labelMedium)}}}
 }}}
 if(choosing)AlertDialog(onDismissRequest={choosing=false},title={Text("בחירת שלב נוכחי")},text={Column{data.stages.forEach{s->TextButton(onClick={data=data.select(s.id,!patientMode);selected=null;choosing=false}){Text(s.item.situation)}}}},confirmButton={},dismissButton={TextButton(onClick={choosing=false}){Text("ביטול")}})
 if(adding)AlertDialog(onDismissRequest={adding=false},title={Text("מצב חדש במדרג לדוגמה")},text={OutlinedTextField(value=title,onValueChange={title=it},label={Text("המצב")})},confirmButton={TextButton(enabled=title.isNotBlank(),onClick={data=data.copy(stages=data.stages+ExposureStage(ExposureItem(situation=title.trim())));title="";adding=false;choosing=true}){Text("שמירה")}},dismissButton={TextButton(onClick={adding=false}){Text("ביטול")}})
 if(form!=null&&stage!=null)ExposureAttemptsDialog(app,if(patientMode)null else "11111111-1111-4111-8111-111111111111",review=true,stagePreview=stage.record(),stagePart=form!!,onStageSave={r->update(stage.copy(before=r.before,after=r.after));form=null}){form=null}
 }
 @Composable private fun ProgressFact(label:String,value:String){Column(verticalArrangement=Arrangement.spacedBy(6.dp)){Text(label,style=MaterialTheme.typography.labelSmall);Text(value,style=MaterialTheme.typography.titleMedium)}}
