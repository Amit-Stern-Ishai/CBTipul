import "./google-calendar.css";
import {useEffect,useMemo,useReducer,useState,useRef} from 'react';
import {supabase} from '../data/client';
import {guard} from '../data/api';
import {useAuth} from '../auth/Auth';
import {CalendarSyncController,calendarMessage} from '../data/google-calendar-sync';
import copy from './google-calendar-he.json';
export default function GoogleCalendarDebug(){
 const {session}=useAuth(),owner=session!.user.id;
 const [,render]=useReducer(x=>x+1,0),[confirm,setConfirm]=useState(false);
 const model=useMemo(()=>new CalendarSyncController(async(operation,action)=>{
  const done=await guard();
  const {data}=await supabase.auth.getSession();
  if(data.session?.user.id!==owner)throw Error('account_changed');
  const response=await fetch(`/api/google-calendar/${operation}`,{method:'POST',credentials:'same-origin',cache:'no-store',headers:{Authorization:`Bearer ${data.session.access_token}`,'Content-Type':'application/json'},body:JSON.stringify({action})});
  done();if(!response.ok)throw Error('calendar_failed');return response.json();
 },render),[owner]);
 useEffect(()=>{
  void model.perform();const refresh=()=>{if(document.visibilityState==='visible')void model.perform();};
  window.addEventListener('focus',refresh);document.addEventListener('visibilitychange',refresh);
  return()=>{model.close();window.removeEventListener('focus',refresh);document.removeEventListener('visibilitychange',refresh);};
 },[model]);
 const dialog=useRef<HTMLDialogElement>(null);
 useEffect(()=>{if(confirm)dialog.current?.showModal();else dialog.current?.close();},[confirm]);
 const {status,busy,failed,waiting}=model.state;
 async function connect(){
  const tab=window.open('about:blank','_blank');if(tab)tab.opener=null;
  const url=await model.connect();
  if(url&&tab)tab.location.replace(url);else{tab?.close();if(url)model.browserFailed();}
 }
 return <details className="calendar-settings" dir="rtl"><summary>{copy.calendarTitle}</summary><section aria-label={copy.calendarTitle}>
  <label className="calendar-toggle"><input type="checkbox" role="switch" checked={status?.enabled??false} disabled={busy||!status||(!status.authorized&&!status.enabled)} onChange={e=>e.target.checked?setConfirm(true):void model.perform('pause')}/>{copy.calendarSyncTitle}</label>
  {status&&<p role="status">{calendarMessage(status,waiting)}</p>}
  {status?.last_synced_at&&!Number.isNaN(Date.parse(status.last_synced_at))&&<p className="muted">{copy.calendarLastSync} {new Date(status.last_synced_at).toLocaleString('he-IL')}</p>}
  {status&&(!status.authorized||status.issue==='reconnect_required')&&<button className="secondary" disabled={busy} onClick={()=>void connect()}>{copy.googleCalendarConnect}</button>}
  {busy&&<p role="status">{copy.calendarLoading}</p>}
  {failed&&<p role="alert">{copy.calendarFailed}</p>}
  <button className="secondary" disabled={busy} onClick={()=>void model.perform()}>{failed?'ניסיון נוסף':copy.googleCalendarCheck}</button>
  <p className="muted">{copy.calendarPauseExplanation}</p>
  <dialog className="ai-consent-dialog" ref={dialog} onCancel={()=>setConfirm(false)} aria-labelledby="calendar-confirm-title"><h2 id="calendar-confirm-title">{copy.calendarSyncTitle}</h2><p>{copy.calendarEnableExplanation}</p><div className="toolbar"><button onClick={()=>{setConfirm(false);void model.perform('enable');}}>{copy.calendarEnable}</button><button className="secondary" onClick={()=>setConfirm(false)}>ביטול</button></div></dialog>
 </section></details>;
}
