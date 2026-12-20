// Divide cents once across seats, then combine the requested seats. No
// rounding a second time and no change to the actual check or earned tip.
export function groupedChecks(cents:number,guests:number,breaks:number[],seatCents?:number[]){
  const each=Math.floor(cents/guests),extra=cents%guests;
  let first=1;
  return [...breaks,guests].map(last=>{
    const from=first;first=last+1;
    const due=seatCents?seatCents.slice(from-1,last).reduce((sum,n)=>sum+n,0):
      (last-from+1)*each+Math.max(0,Math.min(last,extra)-from+1);
    return {from,to:last,cents:due};
  });
}

// Only the boundaries are decided at greeting. Charges and discounts can
// change until settlement without moving a guest to somebody else's check.
export function splitRequest(size:number,roll:number){
  if(size<2 || roll%3>=(size>=5?2:1))return;
  const count=size>=12?4:size>=8?3:2;
  return Array.from({length:count-1},(_,i)=>Math.min(size-1,Math.floor(size*(i+1)/count)+((roll>>(i+2))&1)));
}
