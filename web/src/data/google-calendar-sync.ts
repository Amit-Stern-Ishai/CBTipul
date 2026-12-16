import copy from '../ui/google-calendar-he.json';
export type CalendarStatus={authorized:boolean;enabled:boolean;calendar_ready:boolean;issue:string|null;last_synced_at:string|null};
export function decodeCalendarStatus(value:unknown):CalendarStatus{
 const v=value as CalendarStatus;
 if(!v||typeof v.authorized!=='boolean'||typeof v.enabled!=='boolean'||typeof v.calendar_ready!=='boolean'||(v.issue!=null&&typeof v.issue!=='string')||(v.last_synced_at!=null&&typeof v.last_synced_at!=='string'))throw Error('invalid_response');
 return {...v,issue:v.issue??null,last_synced_at:v.last_synced_at??null};
}
export function calendarMessage(s:CalendarStatus,waiting=false){
 if(s.issue)return ({retrying:copy.calendarRetrying,reconnect_required:copy.calendarReconnect,calendar_unavailable:copy.calendarUnavailable,calendar_setup_uncertain:copy.calendarUncertain} as Record<string,string>)[s.issue]??copy.calendarFailed;
 if(!s.authorized)return copy.calendarNeedsConnection;
 if(!s.enabled)return copy.calendarPaused;
 if(!s.calendar_ready)return copy.calendarSetupPending;
 return waiting||!s.last_synced_at?copy.calendarSyncPending:copy.calendarWorkerProgress;
}
export class CalendarSyncController{
 state:{status:CalendarStatus|null;busy:boolean;failed:boolean;waiting:boolean}={status:null,busy:false,failed:false,waiting:false};
 private generation=0;private baseline:string|null=null;
 constructor(private request:(operation:'sync'|'connect',action:string)=>Promise<unknown>,private changed:()=>void){}
 close(){this.generation++;this.state={status:null,busy:false,failed:false,waiting:false};}
 private update(p:Partial<typeof this.state>){this.state={...this.state,...p};this.changed();}
 private accept(value:unknown){const s=decodeCalendarStatus(value);this.update({status:s,waiting:this.state.waiting&&s.enabled&&(!s.last_synced_at||s.last_synced_at===this.baseline)});}
 async perform(action='status'){
  if(this.state.busy)return;const epoch=this.generation;
  if(action==='enable')this.baseline=this.state.status?.last_synced_at??null;
  this.update({busy:true,failed:false,waiting:action==='enable'||this.state.waiting});
  try{
   try{const value=await this.request('sync',action);if(epoch!==this.generation)return;this.accept(value);}catch{if(epoch!==this.generation)return;this.update({failed:true,status:null});}
   if(action!=='status'){try{const value=await this.request('sync','status');if(epoch!==this.generation)return;this.accept(value);}catch{if(epoch!==this.generation)return;this.update({failed:true,status:null});}}
  }finally{if(epoch===this.generation)this.update({busy:false});}
 }
 async connect(){
  if(this.state.busy)return null;const epoch=this.generation;this.update({busy:true,failed:false});
  try{const v=await this.request('connect','begin') as {authorization_url:string};if(epoch!==this.generation)return null;const u=new URL(v.authorization_url);if(u.protocol!=='https:'||u.username||u.password)throw Error();return u.href;}
  catch{if(epoch===this.generation)this.update({failed:true});return null;}
  finally{if(epoch===this.generation)this.update({busy:false});}
 }
 browserFailed(){this.update({failed:true});}
}
