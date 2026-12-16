import {it,expect,vi} from 'vitest';
import {forwardCalendar} from '../../functions/api/google-calendar/[operation]';
const ctx=(action='status',extra:Record<string,unknown>={})=>({request:new Request('https://cbtipul.test/api/google-calendar/sync',{method:'POST',headers:{Authorization:'Bearer synthetic-user-token',Origin:'https://cbtipul.test','Content-Type':'application/json'},body:JSON.stringify({action,...extra})}),params:{operation:'sync'},env:{VITE_SUPABASE_URL:'https://synthetic.supabase.co',VITE_SUPABASE_PUBLISHABLE_KEY:'synthetic-public'}});
it('forwards only the caller token and action, with no cache or credential substitution',async()=>{
 const transport=vi.fn(async()=>Response.json({authorized:true,enabled:true,calendar_ready:false,issue:null,last_synced_at:null}));
 const r=await forwardCalendar(ctx('enable'),transport);expect(r.status).toBe(200);expect(r.headers.get('Cache-Control')).toBe('no-store');const [url,init]=transport.mock.calls[0] as unknown as [URL,RequestInit];expect(url.href).toBe('https://synthetic.supabase.co/functions/v1/google-calendar-sync');expect(init.body).toBe('{"action":"enable"}');expect((init.headers as Record<string,string>).Authorization).toBe('Bearer synthetic-user-token');
});
it('rejects cross-origin, identity fields, wrong action, and missing auth before forwarding',async()=>{
 const transport=vi.fn();const cross=ctx();cross.request.headers.set('Origin','https://evil.test');expect((await forwardCalendar(cross,transport)).status).toBe(403);
 expect((await forwardCalendar(ctx('enable',{patient_id:'synthetic'}),transport)).status).toBe(400);
 expect((await forwardCalendar(ctx('delete'),transport)).status).toBe(400);
 const no=ctx();no.request.headers.delete('Authorization');expect((await forwardCalendar(no,transport)).status).toBe(401);expect(transport).not.toHaveBeenCalled();
});
it('does not relay upstream bodies, redirects, or cookies',async()=>{
 const r=await forwardCalendar(ctx(),async()=>new Response('sensitive upstream body',{status:403,headers:{'Set-Cookie':'secret'}}));expect(await r.json()).toEqual({error:'calendar_request_failed'});expect(r.headers.has('Set-Cookie')).toBe(false);
 const c=ctx('begin');c.params.operation='connect';const b=await forwardCalendar(c,async()=>Response.json({authorization_url:'https://accounts.google.com/synthetic',refresh_token:'never-return'}));expect(await b.json()).toEqual({authorization_url:'https://accounts.google.com/synthetic'});
});
