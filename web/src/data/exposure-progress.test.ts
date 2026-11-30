import {it,expect,vi} from 'vitest';
vi.mock('./client',()=>({supabase:{}}));
import {progressFixture,logPractice,undoPractice,selectStage} from './exposure-progress';
it('manual order owns stage state and distinct unrated/zero values',()=>{const p=progressFixture();const reordered={...p,stages:[...p.stages].reverse()};expect(reordered.stages.find(s=>s.id===p.current)?.practices).toHaveLength(3);expect(reordered.current).toBe(p.current);expect(p.stages[2].difficulty).toBe(0);expect(p.stages[3].difficulty).toBeNull()});
it('same log ID retries once; undo only exact record and no stage advance',()=>{const p=progressFixture(),id=p.current!;const a=logPractice(logPractice(p,id,'x','2026-11-30'),id,'x','2026-11-30');expect(a.stages[1].practices).toHaveLength(4);const b=undoPractice(a,id,'x');expect(b.stages[1].practices).toHaveLength(3);expect(b.stages[0].practices).toHaveLength(1);expect(b.current).toBe(id)});
it('patient cannot change stage and completion does not auto advance',()=>{const p=progressFixture('after');expect(()=>selectStage(p,p.stages[0].id,false)).toThrow();expect(p.current).toBe(p.stages[1].id);expect(selectStage(p,p.stages[0].id,true).current).toBe(p.stages[0].id)});
