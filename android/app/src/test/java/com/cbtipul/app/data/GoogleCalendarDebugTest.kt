package com.cbtipul.app.data
import org.junit.Test
import org.junit.Assert.*
class GoogleCalendarDebugTest {
 @Test fun responseAndSafeErrors(){
  assertEquals(true,GoogleCalendarDebugCodec.decode("""{"authorized":true}""",false).authorized)
  assertEquals(false,GoogleCalendarDebugCodec.decode("""{"authorized":false}""",false).authorized)
  assertEquals("https://accounts.google.com/auth",GoogleCalendarDebugCodec.decode("""{"authorization_url":"https://accounts.google.com/auth"}""",true).url)
  assertEquals("access_denied",GoogleCalendarDebugCodec.code("""{"error":"access_denied"}"""))
  assertNull(GoogleCalendarDebugCodec.code("""{"error":"https://example.com/?token=secret"}"""))
 }
 @Test(expected=IllegalArgumentException::class) fun rejectsUnsafeURL(){GoogleCalendarDebugCodec.decode("""{"authorization_url":"file:///tmp/test"}""",true)}
}
