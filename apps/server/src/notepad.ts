import {ApiError,type Database} from "./types.js";

export function readNotepad(db:Database,id:string){
  const row=db.prepare("SELECT revision,content_json FROM character_notepads WHERE character_id=?").get(id);
  return row?{characterId:id,revision:Number(row.revision),...JSON.parse(String(row.content_json))}:{characterId:id,revision:0,page:0,pages:[[]]};
}

export function saveNotepad(db:Database,id:string,body:Record<string,unknown>){
  const {revision,page,pages}=body;
  if(body.characterId!==id)throw new ApiError(409,"Your character changed. Reopen the notepad.");
  if(typeof revision!=="number"||!Number.isSafeInteger(revision)||revision<0||typeof page!=="number"||!Number.isInteger(page)||!Array.isArray(pages)||!pages.length||pages.length>100||page<0||page>=pages.length)
    throw new ApiError(400,"Choose a valid notepad page.");
  const clean=pages.map(entries=>{
    if(!Array.isArray(entries)||entries.length>500)throw new ApiError(400,"A notepad page contains too many entries.");
    return entries.map(note=>{
      if(!note||typeof note!=="object"||Array.isArray(note))throw new ApiError(400,"Invalid notepad entry.");
      if(Array.isArray(note.ink)){
        if(!note.ink.length||note.ink.length>16000||note.ink.length%2||!note.ink.every((n:unknown,i:number)=>typeof n==="number"&&Number.isFinite(n)&&n>=0&&n<=(i%2?475:334)))throw new ApiError(400,"Invalid notepad drawing.");
        return {ink:note.ink};
      }
      if(typeof note.text!=="string"||note.text.length>12000||typeof note.x!=="number"||!Number.isFinite(note.x)||note.x<0||note.x>284||typeof note.y!=="number"||!Number.isFinite(note.y)||note.y<0||note.y>447)throw new ApiError(400,"Invalid notepad text.");
      return {x:note.x,y:note.y,text:note.text};
    });
  });
  const content=JSON.stringify({page,pages:clean});
  if(Buffer.byteLength(content)>240*1024)throw new ApiError(413,"Notepad is full. Tear out unused pages before saving.");
  const current=db.prepare("SELECT revision,content_json FROM character_notepads WHERE character_id=?").get(id);
  if(current?.content_json===content)return readNotepad(db,id); // Safe retry if the response was interrupted.
  if(Number(current?.revision??0)!==revision)throw new ApiError(409,"The notepad changed on another device. Reopen to merge both versions.");
  db.prepare(`INSERT INTO character_notepads(character_id,revision,content_json,updated_at) VALUES(?,?,?,?)
    ON CONFLICT(character_id) DO UPDATE SET revision=excluded.revision,content_json=excluded.content_json,updated_at=excluded.updated_at`).run(id,revision+1,content,Date.now());
  return readNotepad(db,id);
}
