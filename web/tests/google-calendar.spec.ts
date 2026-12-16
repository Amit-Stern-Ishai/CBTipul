import {test,expect,type BrowserContext} from '@playwright/test';
async function fixture(context:BrowserContext,backend:{authorized:boolean;enabled:boolean;calendar_ready:boolean;issue:string|null;last_synced_at:string|null},calls:string[]){
 const user={id:'synthetic-calendar-therapist',email:'calendar@example.invalid',is_anonymous:false,aud:'authenticated',app_metadata:{provider:'email'},user_metadata:{},created_at:'2026-01-01T00:00:00Z'};
 await context.addInitScript(user=>localStorage.setItem('cbtipul.web.auth',JSON.stringify({access_token:'synthetic-token',refresh_token:'synthetic-refresh',expires_at:Math.floor(Date.now()/1000)+3600,token_type:'bearer',user})),user);
 await context.route('**/api/google-calendar/*',async route=>{
  expect(route.request().headers().authorization).toBe('Bearer synthetic-token');const {action}=route.request().postDataJSON();calls.push(action);
  expect(Object.keys(route.request().postDataJSON())).toEqual(['action']);
  if(action==='begin')return route.fulfill({json:{authorization_url:'https://accounts.google.com/synthetic'}});
  if(action==='enable')backend.enabled=true;
  if(action==='pause'){backend.enabled=false;return route.fulfill({status:502,json:{error:'calendar_request_failed'}});}
  return route.fulfill({json:backend});
 });
 await context.route('https://fixture-cbtipul.supabase.co/**',async route=>{
  const path=new URL(route.request().url()).pathname;const b=route.request().postData()?route.request().postDataJSON():{};
  expect(path).not.toContain('google-calendar');
  const headers={'access-control-allow-origin':'*','access-control-allow-headers':'*'};
  if(route.request().method()==='OPTIONS')return route.fulfill({headers,body:''});
  const data=path.endsWith('/user')?user:path.endsWith('/get-app-context')?{role:'therapist',entitlement:{access:'full'}}:path.endsWith('/get_my_consent')?{therapist_id:user.id,consent_type:b.p_consent_type,required_version:b.p_required_version,accepted_version:b.p_required_version,status:'accepted',accepted_at:'2026-01-01T00:00:00Z',revoked_at:null,revision:1}:path.endsWith('/load-patients')?{records:[],next_cursor:null}:path.endsWith('/patient-names')?{names:[],next_after:null}:[];
  await route.fulfill({headers,json:data});
 });
}
test('production sync controls confirm opt-in, restore shared state and reconcile lost pause',async({context,page,browser},info)=>{
 const backend={authorized:true,enabled:false,calendar_ready:false,issue:null,last_synced_at:null};const calls:string[]=[];await fixture(context,backend,calls);
 await page.goto('/app/');await page.getByText('יומן Google',{exact:true}).click();const toggle=page.getByRole('switch',{name:'סנכרון עם יומן Google'});
 await expect(toggle).not.toBeChecked();await toggle.click();await expect(page.getByRole('dialog')).toContainText('לא יכללו שמות מטופלים או הערות');await page.getByRole('button',{name:'ביטול',exact:true}).click();expect(calls).not.toContain('enable');
 await toggle.click();await page.getByRole('button',{name:'הפעלת סנכרון',exact:true}).click();await expect(toggle).toBeChecked();await expect(page.getByText('הסנכרון הופעל. ממתינים להכנת היומן.',{exact:true})).toBeVisible();
 await page.screenshot({path:info.outputPath('calendar-sync-web.png')});
 const second=await browser.newContext();await fixture(second,backend,calls);const other=await second.newPage();await other.goto('/app/');await other.getByText('יומן Google',{exact:true}).click();await expect(other.getByRole('switch')).toBeChecked();await second.close();
 await toggle.click();await expect(toggle).not.toBeChecked();await expect(page.getByRole('alert')).toContainText('לא ניתן לאשר');await page.getByRole('button',{name:'ניסיון נוסף',exact:true}).click();await expect(page.getByRole('alert')).toHaveCount(0);
 await page.goto('/app/shared/11111111-1111-4111-8111-111111111111/diary_one');await expect(page.getByRole('switch',{name:'סנכרון עם יומן Google'})).toHaveCount(0);
});
test('Pages proxy rejects cross-origin and unauthenticated requests on the real same-origin route',async({request})=>{
 const missing=await request.post('/api/google-calendar/sync',{data:{action:'status'}});expect(missing.status()).toBe(401);expect(missing.headers()['cache-control']).toBe('no-store');
 const cross=await request.post('/api/google-calendar/sync',{headers:{origin:'https://evil.invalid',authorization:'Bearer synthetic'},data:{action:'enable'}});expect(cross.status()).toBe(403);
});
