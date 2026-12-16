// Only caller-session forwarding. No service-role credentials or arbitrary destinations.
type Environment = { VITE_SUPABASE_URL?:string; VITE_SUPABASE_PUBLISHABLE_KEY?:string };
type Context = {request:Request;params:Record<string,string|string[]>;env:Environment};
const reply=(status:number,body:unknown)=>Response.json(body,{status,headers:{'Cache-Control':'no-store','Vary':'Origin','X-Content-Type-Options':'nosniff'}});
export async function forwardCalendar(context:Context,transport:typeof fetch=fetch):Promise<Response>{
 const {request,env}=context,operation=context.params.operation;
 if(request.method!=="POST")return reply(405,{error:"method_not_allowed"});
 const origin=request.headers.get("Origin");
 if((origin && origin!==new URL(request.url).origin)||request.headers.get("Sec-Fetch-Site")==="cross-site")return reply(403,{error:"access_denied"});
 const allowed=operation==="connect"?["begin"]:operation==="sync"?["status","enable","pause"]:[];
 if(!allowed.length)return reply(404,{error:"not_found"});
 const authorization=request.headers.get("Authorization");
 if(!authorization||!/^Bearer [^\s]+$/.test(authorization))return reply(401,{error:"unauthorized"});
 if(!request.headers.get("Content-Type")?.startsWith("application/json"))return reply(415,{error:"invalid_request"});
 let body:unknown;
 try{
  const reader=request.body?.getReader();if(!reader)return reply(400,{error:"invalid_request"});
  let size=0;const parts:Uint8Array[]=[];
  while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>256){await reader.cancel();return reply(413,{error:"invalid_request"});}parts.push(value);}
  body=JSON.parse(new TextDecoder().decode(Uint8Array.from(parts.flatMap(p=>Array.from(p)))));
 }catch{return reply(400,{error:"invalid_request"});}
 if(!body||typeof body!=="object"||Object.keys(body).length!==1||!("action" in body)||typeof body.action!=="string"||!allowed.includes(body.action))return reply(400,{error:"invalid_request"});
 let base:URL;
 try{base=new URL(env.VITE_SUPABASE_URL??"");if(base.protocol!=="https:"||!base.hostname.endsWith(".supabase.co")||base.username||base.password||base.port)throw Error();}catch{return reply(503,{error:"configuration_unavailable"});}
 if(!env.VITE_SUPABASE_PUBLISHABLE_KEY)return reply(503,{error:"configuration_unavailable"});
 try{
  const upstream=await transport(new URL(`/functions/v1/google-calendar-${operation}`,base),{method:"POST",redirect:"error",signal:AbortSignal.timeout(20000),headers:{Authorization:authorization,apikey:env.VITE_SUPABASE_PUBLISHABLE_KEY,'Content-Type':'application/json'},body:JSON.stringify({action:body.action})});
  if(!upstream.ok)return reply(upstream.status,{error:"calendar_request_failed"});
  const value=await upstream.json() as Record<string,unknown>;
  if(operation==="connect"){
   const url=new URL(String(value.authorization_url));if(url.protocol!=="https:"||url.username||url.password)throw Error();
   return reply(200,{authorization_url:url.href});
  }
  if(typeof value.authorized!=="boolean"||typeof value.enabled!=="boolean"||typeof value.calendar_ready!=="boolean"||(value.issue!=null&&typeof value.issue!=="string")||(value.last_synced_at!=null&&typeof value.last_synced_at!=="string"))throw Error();
  return reply(200,{authorized:value.authorized,enabled:value.enabled,calendar_ready:value.calendar_ready,issue:value.issue??null,last_synced_at:value.last_synced_at??null});
 }catch{return reply(502,{error:"calendar_request_failed"});}
}
export const onRequest=(context:Context)=>forwardCalendar(context);
