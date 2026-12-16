import {it,expect} from "vitest";
import {calendarAuthorizationURL,calendarErrorCode} from "./google-calendar-debug";
it("reads HTTPS authorization URLs and safe machine codes only",()=>{
 expect(calendarAuthorizationURL({authorization_url:"https://accounts.google.com/auth"})).toBe("https://accounts.google.com/auth");
 expect(()=>calendarAuthorizationURL({authorization_url:"file:///tmp/test"})).toThrow();
 expect(calendarErrorCode({error:"access_denied"})).toBe("access_denied");
 expect(calendarErrorCode({error:"https://example.com/?token=secret"})).toBeUndefined();
 expect(calendarErrorCode({access_token:"synthetic",message:"private"})).toBeUndefined();
});
