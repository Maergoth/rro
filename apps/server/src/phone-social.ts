import {constants,zstdCompressSync,zstdDecompressSync} from "node:zlib";
import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";

export const PHOTO_BODY_LIMIT=4*1024*1024+4096;
const RGB_BYTES=1280*720*3;
const PREVIEW_BYTES=320*180*3;
const compression={params:{[constants.ZSTD_c_compressionLevel]:1}};

export function installSocial(db:Database){
  db.exec(`CREATE TABLE IF NOT EXISTS phone_photo_frames(
      photo INTEGER PRIMARY KEY REFERENCES phone_photos(id) ON DELETE CASCADE,frame BLOB NOT NULL);
    CREATE TABLE IF NOT EXISTS phone_posts(
      id INTEGER PRIMARY KEY AUTOINCREMENT, author TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      nonce TEXT NOT NULL, body TEXT NOT NULL, posted INTEGER NOT NULL,
      audience TEXT NOT NULL CHECK(audience IN ('everyone','friends')),
      photo INTEGER UNIQUE REFERENCES phone_photos(id) ON DELETE CASCADE, UNIQUE(author,nonce));
    CREATE TABLE IF NOT EXISTS phone_post_images(
      post INTEGER NOT NULL REFERENCES phone_posts(id) ON DELETE CASCADE,
      photo INTEGER NOT NULL REFERENCES phone_photos(id) ON DELETE CASCADE,
      slot INTEGER NOT NULL CHECK(slot BETWEEN 0 AND 3), PRIMARY KEY(post,slot), UNIQUE(post,photo));
    CREATE INDEX IF NOT EXISTS phone_image_source ON phone_post_images(photo);
    CREATE TRIGGER IF NOT EXISTS phone_remove_empty_post AFTER DELETE ON phone_post_images
      WHEN NOT EXISTS(SELECT 1 FROM phone_post_images WHERE post=old.post)
      BEGIN DELETE FROM phone_posts WHERE id=old.post AND body='' AND photo IS NULL; END;
    CREATE INDEX IF NOT EXISTS phone_post_author ON phone_posts(author,id DESC);
    CREATE INDEX IF NOT EXISTS phone_post_scope ON phone_posts(audience,id DESC);`);
  if(db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('social_posts_v1','1')").run().changes){
    db.exec(`INSERT INTO phone_posts(author,nonce,body,posted,audience,photo)
      SELECT author,nonce,caption,posted,'friends',id FROM phone_photos WHERE shared=1 ORDER BY id`);
  }
}

function invalid():never {throw new ApiError(400,"Retake the photo.");}

// Never forward compressed user data. Normalize a fixed-size RGB image and
// derive its preview locally. Old phones can still read the 320 x 180 copy.
function picture(input:Record<string,unknown>){
  if(input.frame===undefined){
    if(typeof input.pixels!=="string" || input.pixels.length!==230400)invalid();
    const pixels=Buffer.from(input.pixels,"base64");
    if(pixels.length!==PREVIEW_BYTES)invalid();
    return {pixels,frame:null};
  }
  if(typeof input.frame!=="string" || input.frame.length>4*1024*1024 || input.pixels!==undefined)invalid();
  let rgb:Buffer;
  try{
    rgb=zstdDecompressSync(Buffer.from(input.frame,"base64"),{
      params:{[constants.ZSTD_d_windowLogMax]:22},maxOutputLength:RGB_BYTES
    });
  }catch{invalid();}
  if(rgb.length!==RGB_BYTES)invalid();
  const pixels=Buffer.allocUnsafe(PREVIEW_BYTES);
  // Sample the four center pixels in every 4 x 4 block.
  for(let y=0,out=0;y<180;y++)for(let x=0,at=(y*4+1)*3840+3;x<320;x++,at+=12)
    for(let i=at;i<at+3;i++)pixels[out++]=(rgb[i]!+rgb[i+3]!+rgb[i+3840]!+rgb[i+3843]!+2)>>2;
  return {pixels,frame:zstdCompressSync(rgb,compression)};
}

function pixelsFor(db:Database,photo:number,full:boolean){
  if(full){
    const row=db.prepare("SELECT frame FROM phone_photo_frames WHERE photo=?").get(photo);
    if(row)return {frame:Buffer.from(row.frame as Uint8Array).toString("base64")};
  }
  const {pixels}=db.prepare("SELECT pixels FROM phone_photos WHERE id=?").get(photo)!;
  return {pixels:Buffer.from(pixels as Uint8Array).toString("base64")};
}

function audience(input:Record<string,unknown>){
  if(input.audience===undefined||input.audience==="friends")return "friends";
  if(input.audience==="everyone")return "everyone";
  throw new ApiError(400,"Choose Everyone or Friends.");
}

// A post ID is not permission to see its picture. Rejoin the relationship and
// block list even for an enlarged photo opened from a previously loaded page.
const source=`FROM phone_posts p JOIN characters c ON c.id=p.author
  LEFT JOIN contacts f ON f.low=MIN(p.author,?) AND f.high=MAX(p.author,?)
  WHERE c.retired_period IS NULL AND length(c.name)>0
  AND NOT EXISTS(SELECT 1 FROM account_bans b WHERE b.account_id=c.account_id)
  AND f.state IS NOT 'blocked'
  AND (p.author=? OR (c.account_id<>(SELECT account_id FROM characters WHERE id=?)
    AND (f.state='friends' OR p.audience='everyone')))`;

export function social(db:Database,me:string,input:Record<string,unknown>,now:number){
  const op=input.action;
  const before=Number.isSafeInteger(input.before)?Number(input.before):Number.MAX_SAFE_INTEGER;
  if(op==="timeline"){
    const scope=input.scope==="mine"?"AND p.author=?":input.scope==="friends"?"AND (p.author=? OR f.state='friends')":"";
    const posts=db.prepare(`SELECT p.id,p.author,c.name,p.body,p.posted,p.audience,
      COALESCE(p.photo,(SELECT photo FROM phone_post_images WHERE post=p.id ORDER BY slot LIMIT 1)) photo,
      (SELECT COUNT(*) FROM phone_post_images WHERE post=p.id) attached,
      CASE WHEN p.author=? THEN 'mine' WHEN f.state='friends' THEN 'friend'
        WHEN f.sender=? THEN 'sent' WHEN f.sender IS NOT NULL THEN 'incoming' ELSE 'new' END relation
      ${source} AND p.id<? ${scope} ORDER BY p.id DESC LIMIT 11`).all(me,me,me,me,me,me,before,...(scope?[me]:[]));
    const more=posts.length>10;
    if(more)posts.pop();
    return {posts,more};
  }
  if(op==="post-photo"){
    if(!Number.isSafeInteger(input.id))invalid();
    const slot=input.index===undefined?0:input.index;
    if(typeof slot!=="number" || !Number.isSafeInteger(slot) || slot<0 || slot>3)invalid();
    const post=db.prepare("SELECT p.id,p.photo "+source+" AND p.id=?").get(me,me,me,me,Number(input.id));
    if(!post)throw new ApiError(404,"This photo is unavailable.");
    const id=post.photo?(slot===0?post.photo:null):
      db.prepare("SELECT photo FROM phone_post_images WHERE post=? ORDER BY slot LIMIT 1 OFFSET ?").get(Number(post.id),slot)?.photo;
    if(!id)throw new ApiError(404,"This photo is unavailable.");
    return pixelsFor(db,Number(id),input.full===true);
  }
  if(op==="post-delete"){
    if(!Number.isSafeInteger(input.id))throw new ApiError(400,"Choose a post.");
    return transaction(db,()=>{
      const deleted=db.prepare("DELETE FROM phone_posts WHERE id=? AND author=? RETURNING photo").get(Number(input.id),me);
      if(!deleted)throw new ApiError(404,"This post is unavailable.");
      if(deleted.photo)db.prepare("DELETE FROM phone_photos WHERE id=? AND author=?").run(deleted.photo,me);
      return {removed:true};
    });
  }
  if(op==="album" && input.grid===true){
    // Only the owner can browse the picker. Use the existing small previews,
    // and never inflate the full-resolution frame for the grid.
    const images=db.prepare("SELECT id,caption FROM phone_photos WHERE author=? AND id<? ORDER BY id DESC LIMIT 7").all(me,before);
    return {more:images.length>6,images:images.slice(0,6).map(row=>({...row,...pixelsFor(db,Number(row.id),false)}))};
  }
  if(op==="feed" || op==="album"){
    const rows=db.prepare(`WITH authors(id) AS (
      SELECT ? UNION SELECT high FROM contacts WHERE low=? AND state='friends'
      UNION SELECT low FROM contacts WHERE high=? AND state='friends')
      SELECT p.id,p.author,c.name,p.caption,p.posted,p.shared,s.audience FROM authors a
      JOIN phone_photos p ON p.author=a.id JOIN characters c ON c.id=p.author
      LEFT JOIN phone_posts s ON s.photo=p.id
      WHERE p.id<? AND c.retired_period IS NULL AND ${op==="feed"?"p.shared=1":"p.author=?"}
      AND NOT EXISTS(SELECT 1 FROM account_bans b WHERE b.account_id=c.account_id)
      ORDER BY p.id DESC LIMIT 2`).all(me,me,me,before,...(op==="feed"?[]:[me]));
    if(!rows[0])return {photo:null};
    return {photo:{...rows[0],...pixelsFor(db,Number(rows[0].id),input.full===true)},more:rows.length>1};
  }
  if(op==="delete"){
    if(!Number.isSafeInteger(input.id))throw new ApiError(400,"Choose a photo.");
    if(!db.prepare("DELETE FROM phone_photos WHERE author=? AND id=?").run(me,Number(input.id)).changes)
      throw new ApiError(409,"That photo is unavailable.");
    return {removed:true};
  }
  const nonce=input.nonce,target=audience(input);
  if(typeof nonce!=="string" || !nonce.length || nonce.length>64 || /[\u0000-\u001f\u007f]/u.test(nonce))
    throw new ApiError(400,"Refresh this post and try again.");
  if(op==="status"){
    const body=input.text??"",photos=input.photos===undefined?[]:input.photos;
    if(!Array.isArray(photos) || photos.length>4 || photos.some(id=>!Number.isSafeInteger(id)||id<=0) ||
        new Set(photos).size!==photos.length)throw new ApiError(400,"Choose up to four different photos.");
    if(typeof body!=="string" || (!body.trim() && !photos.length) || body.length>500 || /[\u0000-\u0009\u000b-\u001f\u007f]/u.test(body))
      throw new ApiError(400,"Write a post of up to 500 characters.");
    return transaction(db,()=>{
      const prior=db.prepare("SELECT id,photo,body,audience FROM phone_posts WHERE author=? AND nonce=?").get(me,nonce);
      if(prior){
        const saved=db.prepare("SELECT photo FROM phone_post_images WHERE post=? ORDER BY slot").all(Number(prior.id));
        if(prior.photo || prior.body!==body.trim() || prior.audience!==target || saved.length!==photos.length ||
            saved.some((row,i)=>row.photo!==photos[i]))throw new ApiError(409,"The post changed. Try again.");
        return {posted:true};
      }
      if(db.prepare("SELECT 1 FROM phone_posts WHERE author=? AND photo IS NULL AND posted>?").get(me,now-5000))
        throw new ApiError(429,"Wait five seconds between updates.");
      const post=db.prepare("INSERT INTO phone_posts(author,nonce,body,posted,audience) VALUES(?,?,?,?,?)")
        .run(me,nonce,body.trim(),now,target);
      if(photos.length){
        const attach=db.prepare("INSERT INTO phone_post_images(post,slot,photo) SELECT ?,?,id FROM phone_photos WHERE author=? AND id=?");
        for(const [slot,id] of photos.entries()){
          if(!attach.run(post.lastInsertRowid,slot,me,id).changes)throw new ApiError(409,"Photo unavailable. Choose another from your album.");
        }
      }
      db.prepare(`DELETE FROM phone_posts WHERE author=? AND photo IS NULL AND id NOT IN
        (SELECT id FROM phone_posts WHERE author=? AND photo IS NULL ORDER BY id DESC LIMIT 32)`).run(me,me);
      return {posted:true};
    });
  }
  const shared=op==="save"?0:1;
  if(typeof input.caption!=="string" || input.caption.length>72 || /[\u0000-\u001f\u007f]/u.test(input.caption))
    throw new ApiError(400,"Use a caption of up to 72 characters.");
  const caption=input.caption.trim();
  const prior=db.prepare(`SELECT p.shared,p.caption,s.audience FROM phone_photos p LEFT JOIN phone_posts s ON s.photo=p.id
    WHERE p.author=? AND p.nonce=?`).get(me,nonce);
  if(prior){
    if(prior.shared!==shared || prior.caption!==caption || (shared && prior.audience!==target))
      throw new ApiError(409,"This photo was already saved. Check the album.");
    return {posted:true};
  }
  if(db.prepare("SELECT 1 FROM phone_posts WHERE author=? AND nonce=?").get(me,nonce))
    throw new ApiError(409,"Refresh this post and try again.");
  if(db.prepare("SELECT 1 FROM phone_photos WHERE author=? AND shared=? AND posted>?").get(me,shared,now-(shared?30000:1000)))
    throw new ApiError(429,shared?"Wait 30 seconds between shares.":"Wait a second between saves.");
  const upload=op==="share"?null:picture(input);
  return transaction(db,()=>{
    let photo:number;
    if(upload){
      const insert=db.prepare("INSERT INTO phone_photos(author,nonce,caption,pixels,posted,shared) VALUES(?,?,?,?,?,?)")
        .run(me,nonce,caption,upload.pixels,now,shared);
      photo=Number(insert.lastInsertRowid);
      if(upload.frame)db.prepare("INSERT INTO phone_photo_frames VALUES(?,?)").run(photo,upload.frame);
    }else{
      if(!Number.isSafeInteger(input.id))invalid();
      const id=Number(input.id);
      const insert=db.prepare(`INSERT INTO phone_photos(author,nonce,caption,pixels,posted,shared)
        SELECT author,?,?,pixels,?,1 FROM phone_photos WHERE author=? AND id=? AND shared=0`).run(nonce,caption,now,me,id);
      if(!insert.changes)throw new ApiError(409,"That photo is unavailable.");
      photo=Number(insert.lastInsertRowid);
      db.prepare("UPDATE phone_photo_frames SET photo=? WHERE photo=?").run(photo,id);
      db.prepare("UPDATE phone_post_images SET photo=? WHERE photo=?").run(photo,id);
      db.prepare("DELETE FROM phone_photos WHERE id=?").run(id);
    }
    if(shared)db.prepare("INSERT INTO phone_posts(author,nonce,body,posted,audience,photo) VALUES(?,?,?,?,?,?)")
      .run(me,nonce,caption,now,target,photo);
    db.prepare(`DELETE FROM phone_photos WHERE author=? AND shared=? AND id NOT IN
      (SELECT id FROM phone_photos WHERE author=? AND shared=? ORDER BY id DESC LIMIT 12)`).run(me,shared,me,shared);
    return {posted:true};
  });
}
