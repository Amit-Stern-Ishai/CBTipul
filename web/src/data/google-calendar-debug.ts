export function calendarErrorCode(value:unknown):string|undefined {
 if(!value||typeof value!=="object")return;
 const row=value as Record<string,unknown>;
 const code=row.code??(typeof row.error==="object"&&row.error?(row.error as Record<string,unknown>).code:row.error);
 return typeof code==="string"&&/^[a-zA-Z][a-zA-Z0-9_-]{0,63}$/.test(code)?code:undefined;
}
export function calendarAuthorizationURL(value:unknown):string {
 const text=(value as {authorization_url?:unknown})?.authorization_url;
 if(typeof text!=="string")throw new Error("invalid_response");
 const url=new URL(text);
 if(url.protocol!=="https:"||url.username||url.password)throw new Error("invalid_response");
 return url.href;
}
