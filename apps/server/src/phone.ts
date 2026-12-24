import {transaction} from "./database.js";
import {installSocial,social} from "./phone-social.js";
import {arcade,installArcade} from "./arcade.js";
import {installRestaurantLogos,phoneFood} from "./restaurant-logos.js";
import {hasPhone,hasPremiumPhone} from "./household.js";
import {ApiError,type Database} from "./types.js";

// Social data is never part of a room snapshot. A thread or one photo is
// requested only while the phone is open. No user-supplied files or codecs.
export function installPhone(db:Database){
  installArcade(db);
  installRestaurantLogos(db);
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
    CREATE TABLE IF NOT EXISTS phone_mail(
      id INTEGER PRIMARY KEY AUTOINCREMENT, low TEXT NOT NULL, high TEXT NOT NULL,
      sender TEXT NOT NULL, recipient TEXT NOT NULL, nonce TEXT NOT NULL,
      subject TEXT NOT NULL, body TEXT NOT NULL, sent INTEGER NOT NULL,
      opened INTEGER NOT NULL DEFAULT 0, hide_sender INTEGER NOT NULL DEFAULT 0, hide_recipient INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY(low,high) REFERENCES contacts(low,high) ON DELETE CASCADE, UNIQUE(sender,nonce));
    CREATE INDEX IF NOT EXISTS mail_inbox ON phone_mail(recipient,id DESC) WHERE hide_recipient=0;
    CREATE INDEX IF NOT EXISTS mail_sent ON phone_mail(sender,id DESC) WHERE hide_sender=0;
    CREATE INDEX IF NOT EXISTS mail_thread ON phone_mail(low,high,id DESC);
    CREATE TABLE IF NOT EXISTS phone_profiles(
      character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
      bio TEXT NOT NULL, interests TEXT NOT NULL, icon TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS phone_photos(
      id INTEGER PRIMARY KEY AUTOINCREMENT, author TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      nonce TEXT NOT NULL, caption TEXT NOT NULL, pixels BLOB NOT NULL, posted INTEGER NOT NULL, UNIQUE(author,nonce));
    CREATE INDEX IF NOT EXISTS author_posts ON phone_photos(author,id DESC);
    CREATE INDEX IF NOT EXISTS phone_sessions ON sessions(last_seen_at);`);
  // Pre-update conversations start read. Existing shared photos retain their audience.
  if(!db.prepare("SELECT 1 FROM pragma_table_info('texts') WHERE name='unread_for'").get())
    db.exec("ALTER TABLE texts ADD COLUMN unread_for TEXT");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('phone_photos') WHERE name='shared'").get())
    db.exec("ALTER TABLE phone_photos ADD COLUMN shared INTEGER NOT NULL DEFAULT 1");
  db.exec("CREATE INDEX IF NOT EXISTS phone_unread ON texts(unread_for) WHERE unread_for IS NOT NULL");
  installSocial(db);
}

function text(v:unknown,max:number,blank=false){
  if(typeof v!=="string" || v.length>max || (!blank && !v.trim()) || /[\u0000-\u001f\u007f]/u.test(v))
    throw new ApiError(400,"Use a single line of up to "+max+" characters.");
  return v.trim();
}

function people(db:Database,me:string,at:number,previews=false,known=false){
  const detail=previews?`(SELECT body FROM texts WHERE low=f.low AND high=f.high ORDER BY id DESC LIMIT 1) AS preview,
      (SELECT COUNT(*) FROM texts WHERE low=f.low AND high=f.high AND unread_for=?) AS unread`:
    "NULL AS preview,0 AS unread";
  const rows=db.prepare(`WITH online AS (
      SELECT DISTINCT character_id id FROM sessions WHERE last_seen_at>=? AND expires_at>?
    ), peers AS (
      SELECT high id FROM contacts WHERE low=? UNION SELECT low FROM contacts WHERE high=?
      ${known?"":"UNION SELECT id FROM online"}
    )
    SELECT c.id,c.name,online.id IS NOT NULL AS online,CASE
      WHEN f.state='friends' THEN 'friend'
      WHEN f.state='blocked' THEN 'blocked'
      WHEN f.sender=? THEN 'sent'
      WHEN f.sender IS NOT NULL THEN 'incoming' ELSE 'online' END AS relation,
      (SELECT sent FROM texts WHERE low=f.low AND high=f.high ORDER BY id DESC LIMIT 1) AS last,
      ${detail}
    FROM peers p JOIN characters c ON c.id=p.id
    JOIN households h ON h.character_id=c.id AND h.phone>0 LEFT JOIN online ON online.id=c.id
    LEFT JOIN contacts f ON f.low=MIN(c.id,?) AND f.high=MAX(c.id,?)
    WHERE c.account_id<>(SELECT account_id FROM characters WHERE id=?) AND c.retired_period IS NULL
      AND (f.state IS NOT 'blocked' OR f.sender=?) AND length(c.name)>0
      AND NOT EXISTS(SELECT 1 FROM account_bans b WHERE b.account_id=c.account_id)
    ORDER BY relation='incoming' DESC,relation='friend' DESC,last DESC,online DESC,c.name COLLATE NOCASE,c.id`)
    .all(at-60_000,at,me,me,me,...(previews?[me]:[]),me,me,me,me);
  return {people:rows};
}

const available=`c.retired_period IS NULL AND length(c.name)>0
  AND NOT EXISTS(SELECT 1 FROM account_bans b WHERE b.account_id=c.account_id)
  AND EXISTS(SELECT 1 FROM households h WHERE h.character_id=c.id AND h.phone>0)`;

export function unreadPhone(db:Database,me:string){
  return db.prepare(`SELECT
    (SELECT COUNT(*) FROM texts t JOIN characters c ON c.id=t.sender WHERE t.unread_for=? AND ${available}) AS messages,
    (SELECT COUNT(*) FROM phone_mail m JOIN characters c ON c.id=m.sender
      WHERE m.recipient=? AND m.opened=0 AND m.hide_recipient=0 AND ${available}) AS mail`).get(me,me)!;
}

function finder(db:Database,me:string,after=""){
  const profile=db.prepare("SELECT bio,interests,icon FROM phone_profiles WHERE character_id=?").get(me)??null;
  // Don't include the rest of a character's private phone data in a profile.
  const cards=db.prepare(`SELECT c.id,c.name,p.bio,p.interests,p.icon
    FROM phone_profiles p JOIN characters c ON c.id=p.character_id
    WHERE p.character_id>? AND c.account_id<>(SELECT account_id FROM characters WHERE id=?) AND ${available}
      AND NOT EXISTS(SELECT 1 FROM contacts WHERE low=MIN(c.id,?) AND high=MAX(c.id,?))
    ORDER BY p.character_id LIMIT 21`).all(after,me,me,me);
  const more=cards.length>20;
  if(more)cards.pop();
  return {profile,cards,more};
}

function mailItem(db:Database,me:string,id:unknown){
  if(!Number.isSafeInteger(id))throw new ApiError(400,"Choose a letter.");
  const row=db.prepare(`SELECT m.id,m.sender,m.recipient,m.subject,m.body,m.sent,c.name,c.id AS peer
    FROM phone_mail m JOIN characters c ON c.id=CASE WHEN m.sender=? THEN m.recipient ELSE m.sender END
    WHERE m.id=? AND ((m.sender=? AND hide_sender=0) OR (m.recipient=? AND hide_recipient=0))
      AND ${available}`).get(me,Number(id),me,me);
  if(!row)throw new ApiError(404,"This letter is unavailable.");
  return row;
}

export type PhoneUpdate="messages"|"mail"|"friends";
type Notify=(id:string,kind:PhoneUpdate)=>void;

export function phone(db:Database,me:string,input:Record<string,unknown>,now=Date.now(),notify?:Notify){
  if(!hasPhone(db,me))throw new ApiError(403,"Buy a phone through the newspaper or a home computer first.");
  if(input.character!==me)throw new ApiError(409,"Reopen the phone for your current character.");
  const op=input.action;
  if(op==="food" || op==="food-favorite")return phoneFood(db,me,input);
  if(op==="arcade-board" || op==="arcade-start" || op==="arcade-finish"){
    if(!hasPremiumPhone(db,me))throw new ApiError(403,"Upgrade your device to play arcade games.");
    return arcade(db,me,input,now);
  }
  if(op==="people")return people(db,me,now,input.previews===true,input.known===true);
  if(op==="unread")return {unread:unreadPhone(db,me)};
  if(op==="finder")return finder(db,me,text(input.after??"",100,true));
  if(op==="profile"){
    if(input.listed===false)db.prepare("DELETE FROM phone_profiles WHERE character_id=?").run(me);
    else {
      const icon=text(input.icon,16),bio=text(input.bio,170),interests=text(input.interests,72,true);
      if(input.listed!==true||!["chef","car","home","earth","music","cart"].includes(icon))
        throw new ApiError(400,"Choose an icon and confirm your listing.");
      db.prepare("INSERT OR REPLACE INTO phone_profiles VALUES(?,?,?,?)").run(me,bio,interests,icon);
    }
    return finder(db,me);
  }
  if(op==="mail"){
    const sent=input.sent===true;
    const before=Number.isSafeInteger(input.before)?Number(input.before):Number.MAX_SAFE_INTEGER;
    const letters=db.prepare(`SELECT m.id,m.subject,m.sent,c.name,c.id AS peer,${sent?"0":"m.opened=0"} AS unread
      FROM phone_mail m JOIN characters c ON c.id=m.${sent?"recipient":"sender"}
      WHERE m.${sent?"sender=? AND m.hide_sender":"recipient=? AND m.hide_recipient"}=0 AND m.id<? AND ${available}
      ORDER BY m.id DESC LIMIT 31`).all(me,before);
    const more=letters.length>30;
    if(more)letters.pop();
    return {letters,more};
  }
  if(op==="mail-open" || op==="mail-delete"){
    const letter=mailItem(db,me,input.id);
    if(op==="mail-delete"){
      transaction(db,()=>{
        const col=letter.sender===me?"hide_sender":"hide_recipient";
        db.prepare("UPDATE phone_mail SET "+col+"=1 WHERE id=?").run(letter.id!);
        db.prepare("DELETE FROM phone_mail WHERE id=? AND hide_sender=1 AND hide_recipient=1").run(letter.id!);
      });
      notify?.(me,"mail");
      return {removed:true};
    }
    if(me===letter.recipient && db.prepare("UPDATE phone_mail SET opened=1 WHERE id=? AND opened=0").run(letter.id!).changes)
      notify?.(me,"mail");
    return {letter};
  }
  if(typeof op==="string" && ["timeline","status","post-photo","post-delete","feed","album","save","share","post","delete"].includes(op))
    return social(db,me,input,now);
  const other=text(input.peer,100);
  const [a,b]=me<other?[me,other]:[other,me];
  if(!db.prepare(`SELECT 1 FROM characters c WHERE id=? AND retired_period IS NULL
    AND account_id<>(SELECT account_id FROM characters WHERE id=?)
    AND NOT EXISTS(SELECT 1 FROM account_bans WHERE account_id=c.account_id)`).get(other,me)
    || !hasPhone(db,other))throw new ApiError(404,"This contact is unavailable.");
  const edge=db.prepare("SELECT sender,state,changed FROM contacts WHERE low=? AND high=?").get(a,b);
  if(edge?.state==="blocked" && (op!=="unblock" || edge.sender!==me))throw new ApiError(403,"This contact is blocked.");
  if(op==="mail-send"){
    if(edge?.state!=="friends")throw new ApiError(403,"Only friends can exchange mail.");
    const subject=text(input.subject,72),nonce=text(input.nonce,64);
    if(typeof input.text!=="string" || input.text.length>1000 || !input.text.trim() || /[\u0000-\u0009\u000b-\u001f\u007f]/u.test(input.text))
      throw new ApiError(400,"Write a letter of up to 1,000 characters.");
    const body=input.text.trim();
    const sent=transaction(db,()=>{
      const existing=db.prepare("SELECT id,recipient,subject,body FROM phone_mail WHERE sender=? AND nonce=?").get(me,nonce);
      if(existing){
        if(existing.recipient!==other || existing.subject!==subject || existing.body!==body)
          throw new ApiError(409,"That letter changed. Try sending it again.");
        return false;
      }
      if(db.prepare("SELECT 1 FROM phone_mail WHERE sender=? AND sent>?").get(me,now-2000))
        throw new ApiError(429,"Please wait a moment between letters.");
      db.prepare("INSERT INTO phone_mail(low,high,sender,recipient,nonce,subject,body,sent) VALUES(?,?,?,?,?,?,?,?)")
        .run(a,b,me,other,nonce,subject,body,now);
      db.prepare(`DELETE FROM phone_mail WHERE low=? AND high=? AND id NOT IN
        (SELECT id FROM phone_mail WHERE low=? AND high=? ORDER BY id DESC LIMIT 80)`).run(a,b,a,b);
      return true;
    });
    if(sent){notify?.(other,"mail");notify?.(me,"mail");}
    return {sent:true};
  }
  if(op==="thread" || op==="send" || op==="read"){
    if(edge?.state!=="friends")throw new ApiError(403,"Only friends can exchange messages.");
    if(op==="read"){
      if(!Number.isSafeInteger(input.id))throw new ApiError(400,"Choose the latest message.");
      if(db.prepare("UPDATE texts SET unread_for=NULL WHERE low=? AND high=? AND unread_for=? AND id<=?")
        .run(a,b,me,Number(input.id)).changes)notify?.(me,"messages");
      return {read:true};
    }
    if(op==="send"){
      const body=text(input.text,200),nonce=text(input.nonce,64);
      const sent=transaction(db,()=>{
        const existing=db.prepare("SELECT low,high,body FROM texts WHERE sender=? AND nonce=?").get(me,nonce);
        if(existing){
          if(existing.low!==a || existing.high!==b || existing.body!==body)throw new ApiError(409,"That message changed. Try again.");
          return false;
        }
        if(db.prepare("SELECT sent FROM texts WHERE low=? AND high=? AND sender=? AND sent>?").get(a,b,me,now-500))
          throw new ApiError(429,"Please wait a moment.");
        db.prepare("INSERT INTO texts(low,high,sender,nonce,body,sent,unread_for) VALUES(?,?,?,?,?,?,?)").run(a,b,me,nonce,body,now,other);
        db.prepare("DELETE FROM texts WHERE low=? AND high=? AND id NOT IN (SELECT id FROM texts WHERE low=? AND high=? ORDER BY id DESC LIMIT 80)").run(a,b,a,b);
        return true;
      });
      if(sent){notify?.(other,"messages");notify?.(me,"messages");}
    }
    return {messages:db.prepare("SELECT id,sender,body,sent,unread_for IS ? AS unread FROM texts WHERE low=? AND high=? ORDER BY id").all(me,a,b)};
  }
  if((op==="request" || op==="like" || op==="post-request") && !edge){
    if(op==="post-request" && (!Number.isSafeInteger(input.id) || !db.prepare(
      "SELECT 1 FROM phone_posts WHERE author=? AND id=? AND audience='everyone'").get(other,Number(input.id))))
      throw new ApiError(409,"That post is no longer available.");
    if(op==="like" && !db.prepare("SELECT 1 FROM phone_profiles WHERE character_id=?").get(other))
      throw new ApiError(409,"That player is no longer listed.");
    if(op==="request" && !db.prepare("SELECT 1 FROM sessions WHERE character_id=? AND expires_at>? AND last_seen_at>=?").get(other,now,now-60000))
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
  notify?.(me,"friends");
  notify?.(other,"friends");
  return op==="like"?{requested:true}:people(db,me,now);
}
