package com.cbtipul.app.ui.settings

import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.cbtipul.app.CbTipulApp
import com.cbtipul.app.R
import com.cbtipul.app.data.GoogleCalendarSync
import kotlinx.coroutines.launch

@Composable fun GoogleCalendarDebugSection(){
 val context=LocalContext.current;val app=context.applicationContext as CbTipulApp
 val owner=app.authRepository.currentUserId();val scope=rememberCoroutineScope()
 val controller=remember(owner){GoogleCalendarSync { endpoint,action -> if(app.authRepository.currentUserId()!=owner)throw kotlinx.coroutines.CancellationException(); app.googleCalendarDebug.request(endpoint,action).also { if(app.authRepository.currentUserId()!=owner)throw kotlinx.coroutines.CancellationException() } }}
 val ui by controller.state.collectAsState()
 var confirm by remember(owner){mutableStateOf(false)}
 val lifecycle=LocalLifecycleOwner.current.lifecycle
 fun refresh(){scope.launch{controller.perform()}}
 LaunchedEffect(owner){controller.perform()}
 DisposableEffect(controller,lifecycle){
  val observer=LifecycleEventObserver{_,event->if(event==Lifecycle.Event.ON_RESUME)refresh()}
  lifecycle.addObserver(observer)
  onDispose{lifecycle.removeObserver(observer);controller.close()}
 }
 val toggleLabel=stringResource(R.string.calendar_sync_title)
 val status=ui.status
 val message=when(status?.issue){
  "retrying"->R.string.calendar_retrying
  "reconnect_required"->R.string.calendar_reconnect
  "calendar_unavailable"->R.string.calendar_unavailable
  "calendar_setup_uncertain"->R.string.calendar_uncertain
  null->when{status==null->null;!status.authorized->R.string.calendar_needs_connection;!status.enabled->R.string.calendar_paused;!status.calendar_ready->R.string.calendar_setup_pending;ui.waiting||status.last_synced_at==null->R.string.calendar_sync_pending;else->R.string.calendar_worker_progress}
  else->R.string.calendar_failed
 }
 Card(Modifier.fillMaxWidth()) { Column(Modifier.padding(androidx.compose.ui.unit.Dp(16f))) {
  Text(stringResource(R.string.calendar_title),style=MaterialTheme.typography.titleMedium)
  Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween){
   Text(stringResource(R.string.calendar_sync_title),Modifier.weight(1f))
   Switch(modifier=Modifier.semantics { contentDescription=toggleLabel },checked=status?.enabled==true,enabled=!ui.busy && status!=null && (status.authorized||status.enabled),onCheckedChange={if(it)confirm=true else scope.launch{controller.perform("pause")}})
  }
  message?.let{Text(stringResource(it),style=MaterialTheme.typography.bodyMedium)}
  status?.last_synced_at?.let{stamp->runCatching{java.time.OffsetDateTime.parse(stamp).toInstant()}.getOrNull()?.let{date->Text(stringResource(R.string.calendar_last_sync)+" "+java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT,java.text.DateFormat.SHORT).format(java.util.Date.from(date)),style=MaterialTheme.typography.bodySmall)}}
  if(status!=null && (!status.authorized||status.issue=="reconnect_required"))TextButton(enabled=!ui.busy,onClick={scope.launch{
   controller.connect()?.let{url->if(app.authRepository.currentUserId()==owner)try{context.startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(url)))}catch(_:Exception){controller.browserFailed()}}
  }}){Text(stringResource(R.string.google_calendar_connect))}
  if(ui.busy)LinearProgressIndicator(Modifier.fillMaxWidth())
  if(ui.failed)Text(stringResource(R.string.calendar_failed),color=MaterialTheme.colorScheme.error)
  TextButton(enabled=!ui.busy,onClick={refresh()}){Text(stringResource(if(ui.failed) R.string.retry_action else R.string.google_calendar_check))}
  Text(stringResource(R.string.calendar_pause_explanation),style=MaterialTheme.typography.bodySmall)
 }}
 if(confirm)AlertDialog(onDismissRequest={confirm=false},title={Text(stringResource(R.string.calendar_sync_title))},text={Text(stringResource(R.string.calendar_enable_explanation))},confirmButton={TextButton(onClick={confirm=false;scope.launch{controller.perform("enable")}}){Text(stringResource(R.string.calendar_enable))}},dismissButton={TextButton(onClick={confirm=false}){Text(stringResource(R.string.cancel))}})
}
