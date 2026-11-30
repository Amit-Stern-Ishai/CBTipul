import Foundation
import Testing
@testable import CBTipul
struct ExposureProgressTests {
 @Test func sameIDRetryAndExactUndo(){var p=ExposureProgressState.fixture();let id=p.current!;p.log(stage:id,id:"x",date:Date());p.log(stage:id,id:"x",date:Date());#expect(p.stages[1].practices.count==4);p.undo(stage:id,id:"x");#expect(p.stages[1].practices.count==3);#expect(p.stages[0].practices.count==1);#expect(p.current==id)}
 @Test func orderAndRole(){var p=ExposureProgressState.fixture("after");let id=p.current!;p.stages.reverse();#expect(p.stages.first{$0.id==id}?.practices.count==3);p.select(p.stages[0].id,therapist:false);#expect(p.current==id);#expect(p.stages.contains{$0.item.difficulty==0});#expect(p.stages.contains{$0.item.difficulty==nil})}
}
