import {it,expect} from 'vitest';
import {CalendarSyncController,calendarMessage,decodeCalendarStatus} from './google-calendar-sync';
const state=(enabled=false,stamp:string|null=null)=>({authorized:true,enabled,calendar_ready:true,issue:null,last_synced_at:stamp});
it('uses server state, reconciles mutations, and waits for fresh worker progress',async()=>{
 let enabled=false,stamp='old';const calls:string[]=[];
 const c=new CalendarSyncController(async(_,a)=>{calls.push(a);if(a==='enable')enabled=true;return state(enabled,stamp);},()=>{});
 await c.perform();await c.perform('enable');expect(c.state.status?.enabled).toBe(true);expect(c.state.waiting).toBe(true);expect(calls).toEqual(['status','enable','status']);stamp='new';await c.perform();expect(c.state.waiting).toBe(false);
});
it('recovers lost mutation, does not guess after failed status, allows retry',async()=>{
 let fail=false;const c=new CalendarSyncController(async(_,a)=>{if(a==='pause'||fail)throw Error();return state();},()=>{});
 await c.perform('pause');expect(c.state.failed).toBe(true);expect(c.state.status?.enabled).toBe(false);fail=true;await c.perform();expect(c.state.status).toBeNull();fail=false;await c.perform();expect(c.state.failed).toBe(false);
});
it('discards stale results and duplicate taps',async()=>{
 let count=0;const c=new CalendarSyncController(async()=>{count++;await c.perform('enable');c.close();return state(true);},()=>{});await c.perform('enable');expect(count).toBe(1);expect(c.state.status).toBeNull();
});
it('distinguishes every issue and validates status',()=>{
 const messages=['retrying','reconnect_required','calendar_unavailable','calendar_setup_uncertain'].map(issue=>calendarMessage({...state(),issue}));expect(new Set(messages).size).toBe(4);expect(()=>decodeCalendarStatus({enabled:true})).toThrow();
});

it('uses the iOS reference copy verbatim',async()=>{
 const {readFileSync}=await import('node:fs');const {default:copy}=await import('../ui/google-calendar-he.json');
 const ios=readFileSync(new URL('../../../ios/Localization.swift',import.meta.url),'utf8');
 for(const [key,text] of Object.entries(copy))expect(ios).toContain(`static let ${key} = "${text}"`);
});
