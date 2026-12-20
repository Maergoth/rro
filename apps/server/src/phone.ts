import {transaction} from "./database.js";
import {arcade,installArcade} from "./arcade.js";
import {hasPhone} from "./household.js";
import {ApiError,type Database} from "./types.js";

// Social data is never part of a room snapshot. A thread or one photo is
// requested only while the phone is open. No user-supplied files or codecs.
export function installPhone(db:Database){
  installArcade(db);
  db.exec(`
    CREATE TABLE IF NOT EXISTS contacts(
      low TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      high TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      sender TEXT NOT NULL, state TEXT NOT NULL, changed INTEGER NOT NULL,
      PRIMARY KEY(low,high), CHECK(low<high));
    CREATE INDEX IF NOT EXISTS contacts_high ON contacts(high);
    CREATE TABLE IF NOT EXISTS texts(
      id INTEGER PRIMARY KEY, low TEXT NOT NULL, high TEXT NOT NULL,
      sender TEXT NOT NULL, nonce TEXT NOT NULL, body TEXT NOT NULL, sent INTEGER NOT NULL,
      FOREIGN KEY(low,high) REFERENCES contacts(low,high) ON DELETE CASCADE, UNIQUE(sender,nonce));
    CREATE INDEX IF NOT EXISTS thread_texts ON texts(low,high,id DESC);
    CREATE TABLE IF NOT EXISTS phone_photos(
      id INTEGER PRIMARY KEY AUTOINCREMENT, author TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      nonce TEXT NOT NULL, caption TEXT NOT NULL, pixels BLOB NOT NULL, posted INTEGER NOT NULL, UNIQUE(author,nonce));
    CREATE INDEX IF NOT EXISTS author_posts ON phone_photos(author,id DESC);
    CREATE INDEX IF NOT EXISTS phone_sessions ON sessions(last_seen_at);`);
}

function text(v:unknown,max:number,blank=false){
  if(typeof v!=="string" || v.length>max || (!blank && !v.trim()) || /[\u0000-\u001f\u007f]/u.test(v))
    throw new ApiError(400,"Use a single line of up to "+max+" characters.");
  return v.trim();
}

function people(db:Database,me:string,at:number){
  const rows=db.prepare(`WITH online AS (
      SELECT DISTINCT character_id id FROM sessions WHERE last_seen_at>=? AND expires_at>?
    ), peers AS (
      SELECT high id FROM contacts WHERE low=? UNION SELECT low FROM contacts WHERE high=? UNION SELECT id FROM online
    )
    SELECT c.id,c.name,online.id IS NOT NULL AS online,CASE
      WHEN f.state='friends' THEN 'friend'
      WHEN f.state='blocked' THEN 'blocked'
      WHEN f.sender=? THEN 'sent'
      WHEN f.sender IS NOT NULL THEN 'incoming' ELSE 'online' END AS relation,
      (SELECT MAX(sent) FROM texts WHERE low=f.low AND high=f.high) AS last
    FROM peers p JOIN characters c ON c.id=p.id
    JOIN households h ON h.character_id=c.id AND h.phone=1 LEFT JOIN online ON online.id=c.id
    LEFT JOIN contacts f ON f.low=MIN(c.id,?) AND f.high=MAX(c.id,?)
    WHERE c.account_id<>(SELECT account_id FROM characters WHERE id=?) AND c.retired_period IS NULL
      AND (f.state IS NOT 'blocked' OR f.sender=?) AND length(c.name)>0
      AND NOT EXISTS(SELECT 1 FROM account_bans b WHERE b.account_id=c.account_id)
    ORDER BY relation='incoming' DESC,relation='friend' DESC,last DESC,online DESC,c.name COLLATE NOCASE,c.id`)
    .all(at-60_000,at,me,me,me,me,me,me,me);
  return {people:rows};
}

export function phone(db:Database,me:string,input:Record<string,unknown>,now=Date.now()){
  if(!hasPhone(db,me))throw new ApiError(403,"Buy a phone through the newspaper or a home computer first.");
  if(input.character!==me)throw new ApiError(409,"Reopen the phone for your current character.");
  const op=input.action;
  if(op==="arcade-board" || op==="arcade-start" || op==="arcade-finish")return arcade(db,me,input,now);
  if(op==="people")return people(db,me,now);
  if(op==="feed"){
    // Page backwards through friends' posts. Verify friendship on every read.
    const before=Number.isSafeInteger(input.before)?Number(input.before):Number.MAX_SAFE_INTEGER;
    const row=db.prepare(`WITH authors(id) AS (
      SELECT ? UNION SELECT high FROM contacts WHERE low=? AND state='friends'
      UNION SELECT low FROM contacts WHERE high=? AND state='friends')
      SELECT p.id,p.author,c.name,p.caption,p.posted FROM authors a JOIN phone_photos p ON p.author=a.id
      JOIN characters c ON c.id=p.author WHERE p.id<? AND c.retired_period IS NULL
      AND NOT EXISTS(SELECT 1 FROM account_bans b WHERE b.account_id=c.account_id)
      ORDER BY p.id DESC LIMIT 2`).all(me,me,me,before);
    if(!row[0])return {photo:null};
    const pixels=db.prepare("SELECT pixels FROM phone_photos WHERE id=?").get(row[0].id!)!.pixels as Uint8Array;
    return {photo:{...row[0],pixels:Buffer.from(pixels).toString("base64")},more:row.length>1};
  }
  if(op==="delete"){
    if(!Number.isSafeInteger(input.id))throw new ApiError(400,"Choose a photo.");
    if(!db.prepare("DELETE FROM phone_photos WHERE author=? AND id=?").run(me,Number(input.id)).changes)
      throw new ApiError(409,"That photo is unavailable.");
    return {removed:true};
  }
  if(op==="post"){
    const caption=text(input.caption,72,true),nonce=text(input.nonce,64);
    if(typeof input.pixels!=="string" || input.pixels.length!==230400)throw new ApiError(400,"Retake the photo.");
    const pixels=Buffer.from(input.pixels,"base64");
    if(pixels.length!==320*180*3)throw new ApiError(400,"Retake the photo.");
    return transaction(db,()=>{
      if(db.prepare("SELECT 1 FROM phone_photos WHERE author=? AND nonce=?").get(me,nonce))return {posted:true};
      if(db.prepare("SELECT 1 FROM phone_photos WHERE author=? AND posted>?").get(me,now-30000))
        throw new ApiError(429,"Wait 30 seconds between photos.");
      db.prepare("INSERT INTO phone_photos(author,nonce,caption,pixels,posted) VALUES(?,?,?,?,?)").run(me,nonce,caption,pixels,now);
      db.prepare("DELETE FROM phone_photos WHERE author=? AND id NOT IN (SELECT id FROM phone_photos WHERE author=? ORDER BY id DESC LIMIT 12)").run(me,me);
      return {posted:true};
    });
  }
  const other=text(input.peer,100);
  const [a,b]=me<other?[me,other]:[other,me];
  if(!db.prepare(`SELECT 1 FROM characters c WHERE id=? AND retired_period IS NULL
    AND account_id<>(SELECT account_id FROM characters WHERE id=?)
    AND NOT EXISTS(SELECT 1 FROM account_bans WHERE account_id=c.account_id)`).get(other,me)
    || !hasPhone(db,other))throw new ApiError(404,"This contact is unavailable.");
  const edge=db.prepare("SELECT sender,state,changed FROM contacts WHERE low=? AND high=?").get(a,b);
  if(edge?.state==="blocked" && (op!=="unblock" || edge.sender!==me))throw new ApiError(403,"This contact is blocked.");
  if(op==="thread" || op==="send"){
    if(edge?.state!=="friends")throw new ApiError(403,"Only friends can exchange messages.");
    if(op==="send"){
      const body=text(input.text,200),nonce=text(input.nonce,64);
      transaction(db,()=>{
        if(db.prepare("SELECT 1 FROM texts WHERE sender=? AND nonce=?").get(me,nonce))return;
        if(db.prepare("SELECT sent FROM texts WHERE low=? AND high=? AND sender=? AND sent>?").get(a,b,me,now-500))
          throw new ApiError(429,"Please wait a moment.");
        db.prepare("INSERT INTO texts(low,high,sender,nonce,body,sent) VALUES(?,?,?,?,?,?)").run(a,b,me,nonce,body,now);
        db.prepare("DELETE FROM texts WHERE low=? AND high=? AND id NOT IN (SELECT id FROM texts WHERE low=? AND high=? ORDER BY id DESC LIMIT 80)").run(a,b,a,b);
      });
    }
    return {messages:db.prepare("SELECT id,sender,body,sent FROM texts WHERE low=? AND high=? ORDER BY id").all(a,b)};
  }
  if(op==="request" && !edge){
    if(!db.prepare("SELECT 1 FROM sessions WHERE character_id=? AND expires_at>? AND last_seen_at>=?").get(other,now,now-60000))
      throw new ApiError(409,"That player has gone offline.");
    if(Number(db.prepare("SELECT COUNT(*) n FROM contacts WHERE sender=? AND state='request'").get(me)!.n)>=32)
      throw new ApiError(409,"Withdraw an unanswered invitation before sending another.");
    db.prepare("INSERT INTO contacts VALUES(?,?,?,'request',?)").run(a,b,me,now);
  }else if(op==="accept" && edge?.state==="request" && edge.sender===other){
    db.prepare("UPDATE contacts SET state='friends',changed=? WHERE low=? AND high=?").run(now,a,b);
  }else if((op==="remove" && edge?.state==="friends") || (op==="unblock" && edge?.state==="blocked") || (op==="cancel" && edge?.state==="request")){
    db.prepare("DELETE FROM contacts WHERE low=? AND high=?").run(a,b);
  }else if(op==="block"){
    db.prepare("INSERT OR REPLACE INTO contacts VALUES(?,?,?,'blocked',?)").run(a,b,me,now);
  }else throw new ApiError(409,"This contact changed. Refresh your friends list.");
  return people(db,me,now);
}
