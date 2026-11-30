package com.cbtipul.app.data
import org.junit.Test
import org.junit.Assert.*
class ExposureProgressTest{
 @Test fun retryUndoAndOrder(){val p=ExposureProgress.fixture();val id=p.current!!;val a=p.log(id,"x","2026-11-30").log(id,"x","2026-11-30");assertEquals(4,a.stages[1].practices.size);val b=a.undo(id,"x");assertEquals(3,b.stages[1].practices.size);assertEquals(1,b.stages[0].practices.size);assertEquals(3,b.copy(stages=b.stages.reversed()).stages.find{it.id==id}!!.practices.size);assertEquals(id,b.current)}
 @Test fun rolesAndNoAdvance(){val p=ExposureProgress.fixture("after");assertEquals(p.current,p.select(p.stages[0].id,false).current);assertEquals(p.stages[1].id,p.current);assertEquals(0,p.stages[2].item.difficulty);assertNull(p.stages[3].item.difficulty)}
}
