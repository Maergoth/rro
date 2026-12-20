import {AUCTION_COPIES,transaction} from "./database.js";
import {auctionSets,furnishings,furnitureById,storageLimit} from "./home-layout.js";
import {deliverFurniture,ownedFurniture} from "./housing.js";
import type {Database} from "./types.js";

const keys=[...auctionSets,"fixtures"];
const collections=keys.map(slug=>furnishings.filter(f=>f.auctionOnly&&(f.collection||"fixtures")===slug));
type Round={round:number;endsAt:number};
type Bidder={id:string;characterId:string};

// Pin the visible lots for the round. Deploying a new catalog must
// never change the identity, reserve or quantity of an open auction.
export function furnitureOffers(db:Database,{id,characterId}:Bidder,{round,endsAt}:Round,now:number){
  const owned=ownedFurniture(db,characterId);
  const read=db.prepare(`SELECT l.*,b.bid,b.character_id,
    (SELECT COUNT(*) FROM furniture_bids WHERE round=l.round AND collection=l.collection) bidders
    FROM furniture_lots l LEFT JOIN furniture_bids b ON l.round=b.round AND l.collection=b.collection AND b.account_id=?
    WHERE l.round=? AND l.collection=?`);
  const last=db.prepare(`SELECT l.item_id,b.result,b.bid,c.name FROM furniture_bids b
    JOIN furniture_lots l USING(round,collection) JOIN characters c ON c.id=b.character_id
    WHERE b.account_id=? AND b.collection=? AND b.round<? AND b.result!='pending' ORDER BY b.round DESC LIMIT 1`);
  return collections.flatMap((pieces,index)=>{
    const slug=keys[index]!;
    let lot=read.get(id,round,slug);
    if(!lot){
      // Stagger the rotation so the sets feature different rooms.
      const offset=round+Math.floor(index*pieces.length/collections.length);
      const item=pieces[((offset%pieces.length)+pieces.length)%pieces.length]!;
      db.prepare("INSERT OR IGNORE INTO furniture_lots VALUES(?,?,?,?,?)").run(round,slug,item.id,item.priceCents,AUCTION_COPIES);
      lot=read.get(id,round,slug)!;
    }
    const item=furnitureById.get(String(lot.item_id));
    if(!item?.auctionOnly||(item.collection||"fixtures")!==slug)return [];
    const previous=last.get(id,slug,round);
    return [{id:"home-"+round+"-"+item.id,lotId:slug,item,priceCents:Number(lot.reserve),limit:Number(lot.copies),
      endsAt,serverTime:now,bidders:Number(lot.bidders),bidCents:Number(lot.bid??0),purchased:false,
      otherCharacter:!!lot.character_id&&lot.character_id!==characterId,
      ownedQuantity:owned.filter(i=>i===item.id).length,storageFree:storageLimit-owned.length,
      collected:pieces.filter(piece=>owned.includes(piece.id)).length,setSize:pieces.length,
      last:previous?{item:furnitureById.get(String(previous.item_id))?.name,character:previous.name,
        result:previous.result,paidCents:previous.result==="won"?previous.bid:0}:null}];
  });
}

export function settleFurniture(db:Database,round:number,now:number){
  if(!db.prepare("SELECT 1 FROM furniture_bids WHERE round<? AND result='pending' LIMIT 1").get(round))return;
  transaction(db,()=>{
    // Process oldest first. Each later lot sees the balance and storage
    // remaining after gear and earlier furniture awards.
    const lots=db.prepare(`SELECT l.* FROM furniture_lots l JOIN
      (SELECT DISTINCT round,collection FROM furniture_bids WHERE round<? AND result='pending')
      USING(round,collection) ORDER BY round,collection`).all(round);
    const bids=db.prepare(`SELECT b.rowid,b.*,c.cash_cents,k.generation current_generation
      FROM furniture_bids b JOIN characters c ON c.id=b.character_id AND c.account_id=b.account_id
      JOIN careers k ON k.character_id=c.id WHERE b.round=? AND b.collection=? AND b.result='pending'
      ORDER BY b.bid DESC,b.placed_at,b.rowid`);
    const finish=db.prepare("UPDATE furniture_bids SET result=? WHERE rowid=? AND result='pending'");
    for(const lot of lots){
      const item=furnitureById.get(String(lot.item_id));
      let left=Number(lot.copies);
      for(const b of bids.all(lot.round!,lot.collection!)){
        let result="outbid";
        if(left>0){
          if(!item?.auctionOnly||(item.collection||"fixtures")!==lot.collection||b.current_generation!==b.generation||
            Number(b.bid)<Number(lot.reserve))result="unavailable";
          else if(Number(b.cash_cents)<Number(b.bid))result="unfunded";
          else if(!deliverFurniture(db,String(b.character_id),item.id,Number(b.bid),now))result="unavailable";
          else{result="won";left--;}
        }
        finish.run(result,b.rowid!);
      }
    }
  });
}
