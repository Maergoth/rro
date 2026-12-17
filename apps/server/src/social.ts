import {newId,transaction} from "./database.js";
import {prepareOnce} from "./statements.js";
import {ApiError,type Database} from "./types.js";

const INBOX_LIMIT=30;

const mutedInShift=prepareOnce(
    "SELECT m.target_id FROM character_mutes m JOIN shift_presences p ON p.character_id=m.target_id " +
    "WHERE m.character_id=? AND p.service_shift_id=? ORDER BY m.target_id"
  );
const inboxMessages=prepareOnce(
    "SELECT i.message_id AS id,i.sender AS fromId,i.recipient AS toId,i.body AS text,i.sent_at AS sentAt," +
      "a.name AS fromName,b.name AS toName FROM shift_inbox i " +
      "JOIN characters a ON a.id=i.sender JOIN characters b ON b.id=i.recipient " +
      "WHERE i.shift_id=? AND i.character_id=? ORDER BY i.sequence"
  );

// Never add a mailbox to the shared shift snapshot.
export function privateInbox(db:Database,shift:string,viewer:string) {
  const mutedIds=mutedInShift(db).all(viewer,shift).map(row=>String(row.target_id));
  const messages=inboxMessages(db).all(shift,viewer);
  return {mutedIds,messages};
}

function messageText(raw:unknown) {
  if(typeof raw!=="string")throw new ApiError(400,"Enter a message.");
  const text=raw.trim();
  // One line of plain text. Allow emoji, including joined sequences.
  if(!/[^\s\p{Cf}\p{M}]/u.test(text) || [...text].length>240 ||
    /[\p{Cc}\p{Cs}\p{Zl}\p{Zp}\p{Bidi_Control}]/u.test(text))
    throw new ApiError(400,"Send a single line of 1–240 characters.");
  return text;
}

export function socialCommand(db:Database,shift:string,actor:string,id:string,
  type:"social.dm"|"social.mute",payload:Record<string,unknown>) {
  const targetId=payload.targetId;
  if(typeof targetId!=="string" || !targetId || targetId===actor)
    throw new ApiError(400,"Choose another player.");
  return transaction(db,()=>{
    const peer=db.prepare("SELECT left_at FROM shift_presences WHERE service_shift_id=? AND character_id=?")
      .get(shift,targetId);
    if(!peer || (type==="social.dm" && peer.left_at!==null))
      throw new ApiError(409,"That player is no longer in this shift.");
    const now=Date.now();
    // Count on the server clock, so sending a bundled burst, changing
    // recipient or reconnecting cannot reset the short cooldown.
    const recent=db.prepare(
      "SELECT COUNT(*) AS n FROM command_log WHERE service_shift_id=? AND character_id=? " +
      "AND command_type IN ('social.dm','social.mute') AND command_type=? AND created_at>?"
    ).get(shift,actor,type,now-5000)!;
    if(Number(recent.n)>=(type==="social.dm"?5:10))
      throw new ApiError(429,"Wait a moment before trying again.");
    let result:Record<string,unknown>;
    if(type==="social.mute"){
      if(typeof payload.muted!=="boolean")throw new ApiError(400,"Choose mute or unmute.");
      // A player can change a mute even after the other party has left.
      if(payload.muted)
        db.prepare("INSERT INTO character_mutes(character_id,target_id) VALUES(?,?) ON CONFLICT DO NOTHING").run(actor,targetId);
      else db.prepare("DELETE FROM character_mutes WHERE character_id=? AND target_id=?").run(actor,targetId);
      result={targetId,muted:payload.muted};
    }else{
      const text=messageText(payload.text);
      if(db.prepare("SELECT 1 FROM character_mutes WHERE (character_id=? AND target_id=?) OR (character_id=? AND target_id=?)")
        .get(actor,targetId,targetId,actor))throw new ApiError(409,"Direct messages are unavailable for this conversation.");
      const message=newId("dm");
      const add=db.prepare("INSERT INTO shift_inbox(shift_id,character_id,message_id,sender,recipient,body,sent_at) VALUES(?,?,?,?,?,?,?)");
      const trim=db.prepare("DELETE FROM shift_inbox WHERE sequence IN (SELECT sequence FROM shift_inbox " +
        "WHERE shift_id=? AND character_id=? ORDER BY sequence DESC LIMIT -1 OFFSET ?)");
      for(const viewer of [actor,targetId]){
        add.run(shift,viewer,message,actor,targetId,text,now);
        trim.run(shift,viewer,INBOX_LIMIT);
      }
      result={targetId,sent:true};
    }
    // Save only the receipt for retries. Message text never enters the
    // gameplay log. Both copies and all receipts expire at shift close.
    db.prepare("INSERT INTO command_log(service_shift_id,character_id,command_id,command_type,payload_json,result_json,created_at) " +
      "VALUES(?,?,?,?,'{}',?,?)").run(shift,actor,id,type,JSON.stringify(result),now);
    return result;
  });
}
