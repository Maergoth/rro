import {LiveService} from "../dist/server/live-service.js";

// Fixtures that start at the first table use the real opening transition.
// Advance just the door timer, leaving the test's clock, wave and hour intact.
// shift-prep.test.mjs exercises the preceding staff-only interval.
export class ServiceAfterPrep extends LiveService {
  openShift(...args){
    const shift=super.openShift(...args);
    if(!shift.prepUntil)return shift;
    // Service-only tests start with a supplied dry run. Keep opening cash
    // identical so assertions isolate the ticket or settlement being tested.
    // Real purchases and empty kitchens use LiveService in protein-orders.
    const provision=this.db.prepare(`INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents)
      SELECT ?,?,0,200,0 WHERE NOT EXISTS(SELECT 1 FROM protein_lots WHERE restaurant_id=? AND protein=?)`);
    for(const protein of ["patty","steak","medallion"])
      provision.run(args[0],protein,args[0],protein);
    this.advancePrep(shift.prepUntil);
    // Both original parties must be in the room for multi-table handoffs.
    this.advancePrep(shift.prepUntil+10_000);
    return this.shiftSummary(shift.id);
  }
}
