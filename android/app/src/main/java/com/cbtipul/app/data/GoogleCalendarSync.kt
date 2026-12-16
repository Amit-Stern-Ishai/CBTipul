package com.cbtipul.app.data

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable data class GoogleCalendarSyncStatus(val authorized:Boolean,val enabled:Boolean,val calendar_ready:Boolean,val issue:String?=null,val last_synced_at:String?=null)
data class GoogleCalendarSyncUI(val status:GoogleCalendarSyncStatus?=null,val busy:Boolean=false,val failed:Boolean=false,val waiting:Boolean=false)
class GoogleCalendarSync(private val request:suspend(String,String)->String) {
 private val mutable=MutableStateFlow(GoogleCalendarSyncUI())
 val state=mutable.asStateFlow()
 private var generation=0
 private var baseline:String?=null
 private val json=Json{ignoreUnknownKeys=true}
 fun close(){generation++;mutable.value=GoogleCalendarSyncUI()}
 fun browserFailed(){mutable.value=mutable.value.copy(failed=true)}
 private fun accept(body:String){
  val status=json.decodeFromString<GoogleCalendarSyncStatus>(body)
  val waiting=mutable.value.waiting && status.enabled && (status.last_synced_at==null || status.last_synced_at==baseline)
  mutable.value=mutable.value.copy(status=status,waiting=waiting)
 }
 suspend fun perform(action:String="status") {
  if(mutable.value.busy)return
  val epoch=generation
  if(action=="enable")baseline=mutable.value.status?.last_synced_at
  mutable.value=mutable.value.copy(busy=true,failed=false,waiting=action=="enable" || mutable.value.waiting)
  try {
   try{val body=request("google-calendar-sync",action);if(epoch!=generation)return;accept(body)}
   catch(e:CancellationException){throw e}
   catch(_:Exception){if(epoch!=generation)return;mutable.value=mutable.value.copy(status=null,failed=true)}
   if(action!="status") {
    try{val body=request("google-calendar-sync","status");if(epoch!=generation)return;accept(body)}
    catch(e:CancellationException){throw e}
    catch(_:Exception){if(epoch!=generation)return;mutable.value=mutable.value.copy(status=null,failed=true)}
   }
  }finally{if(epoch==generation)mutable.value=mutable.value.copy(busy=false)}
 }
 suspend fun connect():String? {
  if(mutable.value.busy)return null
  val epoch=generation;mutable.value=mutable.value.copy(busy=true,failed=false)
  return try{val body=request("google-calendar-connect","begin");if(epoch==generation)GoogleCalendarDebugCodec.decode(body,true).url else null}
  catch(e:CancellationException){throw e}
  catch(_:Exception){if(epoch==generation)browserFailed();null}
  finally{if(epoch==generation)mutable.value=mutable.value.copy(busy=false)}
 }
}
