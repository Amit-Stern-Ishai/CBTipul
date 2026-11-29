import {describe,it,expect} from 'vitest';
import {attemptBody,newBefore,newAfter} from './exposure-attempts';
describe('exposure attempts contract',()=>{
 it('patient omits identity, therapist includes selected profile',()=>{expect(attemptBody('hierarchy_options',null)).toEqual({action:'hierarchy_options'});expect(attemptBody('list','patient')).toEqual({action:'list',patient_id:'patient'});});
 it('independent partial documents and revisions preserve zero',()=>{const b={...newBefore(),feelings:[{name:'חשש',intensity:0}]};expect(attemptBody('save_before',null,'same',null,b)).toEqual({action:'save_before',attempt_id:'same',expected_revision:null,document:b});expect(b.date).toBeNull();const a=attemptBody('save_after','p','same','after-v',newAfter());expect(a.expected_revision).toBe('after-v');expect(a.document).not.toHaveProperty('before');expect(a.document).not.toHaveProperty('situation');});
 it('stable situation retry and exact cursor',()=>{const s={text:'snapshot',hierarchy_item_id:'item'};expect(attemptBody('save_situation','p','same',null,s)).toEqual(attemptBody('save_situation','p','same',null,s));expect(attemptBody('list',null,undefined,null,undefined,{id:'cursor',created_at:'time'}).cursor).toEqual({id:'cursor',created_at:'time'});});
});
