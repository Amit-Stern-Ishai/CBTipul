import {describe,it,expect} from 'vitest';
import {newArrow,validArrow,arrowBody} from './downward-arrow';
describe('downward arrow contract',()=>{
 it('allows a partial document and explicit null with stable caller ID',()=>{const document=newArrow();expect(validArrow(document)).toBe(true);const first=arrowBody('save','patient','stable',null,document);expect(first).toMatchObject({id:'stable',expected_revision:null,document:{core_belief:null}});expect(arrowBody('save','patient','stable',null,document)).toEqual(first);});
 it('preserves independent questions and order',()=>{const d=newArrow();d.steps.push({question:'second',answer:'answer'});d.steps[0].question='first';expect(arrowBody('save','p','id','v1',d)).toMatchObject({expected_revision:'v1',document:{steps:[{question:'first',answer:''},{question:'second',answer:'answer'}]}});});
 it('enforces field limits without requiring answers or belief',()=>{expect(validArrow({...newArrow(),steps:[{question:' ',answer:''}]})).toBe(false);for(const d of [{...newArrow(),event:'x'.repeat(10001)},{...newArrow(),core_belief:'x'.repeat(501)},{...newArrow(),steps:Array(51).fill({question:'q',answer:''})},{...newArrow(),steps:[{question:'q',answer:'x'.repeat(3001)}]}])expect(validArrow(d)).toBe(false);expect(validArrow({...newArrow(),steps:[],event:'x'.repeat(10000),core_belief:''})).toBe(true);});
});
