package com.cbtipul.app.data
import kotlinx.coroutines.runBlocking
import org.junit.Test
import org.junit.Assert.*
class GoogleCalendarSyncTest {
 private fun body(enabled:Boolean=false,stamp:String?=null)="""{"authorized":true,"enabled":$enabled,"calendar_ready":true,"issue":null,"last_synced_at":${stamp?.let{"\"$it\""}?:"null"}}"""
 @Test fun serverConfirmedAndWaitsForWorker()=runBlocking {
  var enabled=false;var stamp="old";val calls=mutableListOf<String>()
  val c=GoogleCalendarSync{_,a->calls+=a;if(a=="enable")enabled=true;body(enabled,stamp)}
  c.perform();c.perform("enable");assertTrue(c.state.value.status!!.enabled);assertTrue(c.state.value.waiting);assertEquals(listOf("status","enable","status"),calls)
  stamp="new";c.perform();assertFalse(c.state.value.waiting)
 }
 @Test fun lostResponseReconcilesThenReadCanRetry()=runBlocking {
  var failRead=false
  val c=GoogleCalendarSync{_,a->if(a=="pause"||failRead)throw IllegalStateException();body()}
  c.perform("pause");assertTrue(c.state.value.failed);assertFalse(c.state.value.status!!.enabled)
  failRead=true;c.perform();assertNull(c.state.value.status);failRead=false;c.perform();assertFalse(c.state.value.failed)
 }
 @Test fun closeDiscardsLateResponseAndDoubleTap()=runBlocking {
  var calls=0;lateinit var c:GoogleCalendarSync
  c=GoogleCalendarSync{_,_->calls++;c.perform("enable");c.close();body(true)}
  c.perform("enable");assertEquals(1,calls);assertNull(c.state.value.status);assertFalse(c.state.value.busy)
 }
}
