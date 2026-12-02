package com.cbtipul.app.ui.patients
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.cbtipul.app.data.PatientNameRules
import com.cbtipul.app.data.PatientNameSync
import kotlinx.coroutines.launch

@Composable internal fun PatientNameSyncControl(sync:PatientNameSync) {
 val state by sync.state.collectAsStateWithLifecycle()
 val scope=rememberCoroutineScope()
 LaunchedEffect(state.account){sync.refresh(true)}
 LifecycleEventEffect(Lifecycle.Event.ON_RESUME){scope.launch {sync.refresh()}}
}

/** Root-level gate. Completion is a durable device/account checkpoint, not cached consent. */
@Composable internal fun PatientNameMigrationScreen(sync:PatientNameSync, contextKey:String) {
 val state by sync.state.collectAsStateWithLifecycle()
 val scope=rememberCoroutineScope()
 androidx.activity.compose.BackHandler { /* Back cannot expose the clinic. */ }
 LaunchedEffect(contextKey){sync.refresh(true)}
 Surface(Modifier.fillMaxSize()) {
  Column(Modifier.fillMaxSize().safeDrawingPadding().verticalScroll(rememberScrollState()).padding(24.dp),verticalArrangement=Arrangement.spacedBy(20.dp)) {
   Text(PatientNameRules.title,style=MaterialTheme.typography.titleLarge)
   Text(PatientNameRules.notice,style=MaterialTheme.typography.bodyLarge)


   if(state.approvalFailed)Text(androidx.compose.ui.res.stringResource(com.cbtipul.app.R.string.patient_name_approval_failed),color=MaterialTheme.colorScheme.error)
   Button(onClick={scope.launch {sync.decide()}},enabled=!state.busy,modifier=Modifier.fillMaxWidth()){
    Text(if(state.busy) "מעביר שמות…" else "אישור והמשך")
   }
  }
 }
}

@Composable internal fun PatientNamePreparationScreen(sync:PatientNameSync) {
 val state by sync.state.collectAsStateWithLifecycle()
 val scope=rememberCoroutineScope()
 LaunchedEffect(state.account){sync.refresh(true)}
 Box(Modifier.fillMaxSize(),contentAlignment=androidx.compose.ui.Alignment.Center){
  if(state.failed) Column(horizontalAlignment=androidx.compose.ui.Alignment.CenterHorizontally) {
   Text("לא ניתן להשלים את הבדיקה. אפשר לנסות שוב.")
   Button(onClick={scope.launch {sync.refresh(true)}},enabled=!state.busy){Text("ניסיון נוסף")}
  } else CircularProgressIndicator()
 }
}
