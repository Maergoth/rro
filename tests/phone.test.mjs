import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {WebSocket} from "ws";
import {zstdCompressSync,zstdDecompressSync} from "node:zlib";
import {signup,authenticateSession} from "../dist/server/auth.js";
import {PhoneCalls} from "../dist/server/phone-calls.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {phone,installPhone} from "../dist/server/phone.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {attachRealtime} from "../dist/server/realtime.js";
const reg=loadContent();

test("phone contacts require consent, DMs are private and photos follow current permissions",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const [a,b,c]=["Mo","Jo","Vic"].map(name=>signup(db,reg,{username:"phone_"+name,email:name+"@example.invalid",password:"Sample123",displayName:name}).account.characterId);
  const when=Date.now();
  const call=(character,action,peer,fields={},at=when)=>phone(db,character,{character,action,peer,...fields},at);
  assert.throws(()=>call(a,"people"),{status:403});
  for(const [id,code] of [[a,1],[b,3],[c,4]])db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,?,'{}')").run(id,code);
  assert.equal(call(a,"people").people.length,2);
  assert.equal(call(a,"request",b).people.find(p=>p.id===b).relation,"sent");
  assert.throws(()=>call(a,"accept",b),{status:409});
  assert.throws(()=>call(b,"thread",a),{status:403});
  assert.equal(call(b,"accept",a).people.find(p=>p.id===a).relation,"friend");
  for(let i=0;i<2;i++)assert.equal(call(a,"send",b,{text:"Hi Jo!",nonce:"m1"}).messages.length,1);
  assert.equal(call(b,"thread",a).messages[0].body,"Hi Jo!");
  assert.throws(()=>call(a,"thread",b,{character:c}),{status:409});
  assert.throws(()=>call(c,"thread",b),{status:403});
  const snap={pixels:Buffer.alloc(320*180*3,37).toString("base64"),caption:"Evening",nonce:"p1"};
  assert.throws(()=>call(a,"post",null,{...snap,pixels:"abc"}),{status:400});
  for(let i=0;i<2;i++)call(a,"post",null,snap);
  assert.throws(()=>call(a,"post",null,{...snap,nonce:"p2"}),{status:429});
  const {photo,more}=call(b,"feed");
  assert.equal(more,false);
  assert.equal(photo.pixels,snap.pixels);
  assert.equal(call(c,"feed").photo,null);
  assert.throws(()=>call(b,"delete",null,{id:photo.id}),{status:409});
  call(b,"block",a);
  assert.equal(call(b,"feed").photo,null);
  assert.throws(()=>call(a,"unblock",b),{status:403});
  assert.equal(db.prepare("SELECT COUNT(*) n FROM texts").get().n,0);
  assert.equal(call(a,"people").people.length,1);
  call(b,"unblock",a);
  assert.throws(()=>call(b,"send",a,{nonce:"m2",text:"Hi"}),{status:403});
  call(a,"delete",null,{id:photo.id});
  assert.equal(call(a,"feed").photo,null);
});

function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const players=["Moe","Joe","Vee"].map(name=>signup(db,reg,{
    username:"phone_"+name,email:name+"@example.invalid",password:"Sample123",displayName:name
  }));
  const [a,b,c]=players.map(({account:{characterId:id}},i)=>{
    db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,?,'{}')").run(id,i===2?5:1);
    return id;
  });
  const when=Date.now();
  const call=(character,action,peer,fields={},at=when)=>phone(db,character,{character,action,peer,...fields},at);
  const pair=()=>{call(a,"request",b);call(b,"accept",a);};
  const counts=id=>({...call(id,"unread").unread});
  return {db,players,a,b,c,call,counts,pair,when};
}

test("read receipts cover only rendered messages and private mail has per-player deletion",t=>{
  const {db,a,b,c,call,pair,counts,when}=fixture(t);
  pair();
  assert.deepEqual(counts(a),{messages:0,mail:0});
  const id=call(a,"send",b,{text:"one",nonce:"m1"}).messages[0].id;
  call(a,"send",b,{text:"two",nonce:"m2"},when+1000);
  assert.equal(call(b,"people").people.find(p=>p.id===a).preview,null);
  assert.equal(call(b,"people",null,{previews:true}).people.find(p=>p.id===a).unread,2);
  assert.equal(call(b,"thread",a).messages.length,2);
  assert.deepEqual(counts(b),{messages:2,mail:0});
  call(b,"read",a,{id});
  call(a,"read",b,{id:id+1});
  assert.equal(counts(b).messages,1);
  const letter={subject:"See you soon",text:"Hello\nDinner at eight?",nonce:"l1"};
  assert.throws(()=>call(c,"mail-send",b,letter),{status:403});
  assert.throws(()=>call(a,"mail-send",b,{...letter,text:"a".repeat(1001)}),{status:400});
  for(let i=0;i<2;i++)call(a,"mail-send",b,letter);
  assert.throws(()=>call(a,"mail-send",b,{...letter,nonce:"l2"}),{status:429});
  assert.throws(()=>call(a,"mail-send",b,{...letter,subject:"different"}),{status:409});
  installPhone(db);
  assert.deepEqual(counts(b),{messages:1,mail:1});
  const items=call(b,"mail").letters;
  assert.equal(items.length,1);
  assert.equal(items[0].unread,1);
  assert.equal(items[0].body,undefined);
  const mailId={id:items[0].id};
  assert.throws(()=>call(c,"mail-open",null,mailId),{status:404});
  assert.throws(()=>call(c,"mail-delete",null,mailId),{status:404});
  assert.equal(call(a,"mail",null,{sent:true}).letters[0].id,mailId.id);
  call(a,"mail-open",null,mailId);
  assert.equal(counts(b).mail,1);
  call(a,"mail-delete",null,mailId);
  assert.throws(()=>call(a,"mail-open",null,mailId),{status:404});
  assert.equal(call(b,"mail-open",null,mailId).letter.body,letter.text);
  assert.equal(counts(b).mail,0);
  call(b,"mail-delete",null,mailId);
  assert.equal(db.prepare("SELECT count(*) AS n FROM phone_mail").get().n,0);
  for(let i=0;i<82;i++)call(a,"mail-send",b,{...letter,nonce:"p"+i},when+2000*i);
  assert.equal(counts(b).mail,80);
  const first=call(b,"mail");
  assert.equal(first.more,true);
  const next=call(b,"mail",null,{before:first.letters.at(-1).id});
  assert.ok(next.letters[0].id<first.letters.at(-1).id);
  call(b,"remove",a);
  assert.deepEqual(counts(b),{messages:0,mail:0});
  assert.deepEqual(call(a,"mail",null,{sent:true}).letters,[]);
});

test("profiles are opt-in, offline discoverable, explicitly withdrawn and obey blocks",t=>{
  const {db,a,b,c,call}=fixture(t);
  const card={bio:"Meet me on Motor Row",interests:"Fishing",icon:"car",listed:true};
  assert.equal(call(c,"finder").cards.length,0);
  assert.throws(()=>call(c,"profile",null,{...card,listed:1}),{status:400});
  call(a,"profile",null,card);
  assert.equal(call(a,"finder").cards.length,0);
  db.prepare("DELETE FROM sessions WHERE character_id=?").run(a);
  const result=call(c,"finder").cards;
  assert.equal(result.length,1);
  assert.deepEqual({...result[0]},{name:"Moe",id:a,icon:"car",bio:card.bio,interests:"Fishing"});
  call(a,"profile",null,{listed:false});
  assert.throws(()=>call(c,"like",a),{status:409});
  assert.equal(call(c,"finder").cards.length,0);
  call(a,"profile",null,card);
  assert.throws(()=>call(c,"request",a),{status:409});
  call(c,"like",a);
  assert.equal(call(c,"finder").cards.length,0);
  assert.throws(()=>call(c,"send",a,{text:"Hi",nonce:"x"}),{status:403});
  call(a,"accept",c);
  assert.equal(call(c,"people").people.find(p=>p.id===a).relation,"friend");
  call(b,"block",a);
  assert.equal(call(b,"finder").cards.length,0);
  assert.throws(()=>call(b,"like",a),{status:403});
  assert.throws(()=>call(c,"arcade-board",null,{game:"pearl"}),{status:403});
});

test("private captures are visible only to the owner until shared and older photos keep their audience",t=>{
  const {db,a,b,c,call,pair,when}=fixture(t);
  pair();
  const photo={pixels:Buffer.alloc(320*180*3,29).toString("base64"),caption:"A walk",nonce:"private"};
  call(a,"save",null,photo);
  const {id,shared}=call(a,"album").photo;
  assert.equal(shared,0);
  for(const visitor of [a,b,c])assert.equal(call(visitor,"feed").photo,null);
  assert.equal(call(b,"album",a).photo,null);
  const share={id,nonce:"publish",caption:photo.caption};
  assert.throws(()=>call(b,"share",null,share),{status:409});
  call(a,"post",null,{...photo,nonce:"friend"});
  assert.throws(()=>call(a,"share",null,share),{status:429});
  assert.equal(call(a,"album",null,{before:call(a,"album").photo.id}).photo.id,id);
  for(let i=0;i<2;i++)call(a,"share",null,share,when+30001);
  assert.equal(call(b,"feed").photo.pixels,photo.pixels);
  assert.equal(call(c,"feed").photo,null);
  assert.equal(call(a,"album").photo.shared,1);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM phone_photos").get().n,2);
  db.exec("DROP INDEX phone_unread; ALTER TABLE texts DROP COLUMN unread_for; ALTER TABLE phone_photos DROP COLUMN shared");
  installPhone(db);
  assert.equal(call(b,"feed").photo.shared,1);
});

test("private saves resist peer publication and phone ownership is checked on every access",t=>{
  const {db,a,b,c,pair,players,call}=fixture(t);
  pair();
  call(a,"save",null,{pixels:Buffer.alloc(320*180*3,43).toString("base64"),caption:"Private",nonce:"only-me",audience:"everyone"});
  const {id}=call(a,"album").photo;
  for(const actor of [b,c]){
    assert.equal(call(actor,"timeline").posts.length,0);
    assert.throws(()=>call(actor,"post-photo",null,{id,full:true}),{status:404});
    assert.throws(()=>call(actor,"share",null,{id,audience:"everyone",caption:"Public",nonce:"publish"}),{status:409});
    assert.throws(()=>call(actor,"delete",null,{id}),{status:409});
  }
  db.prepare("UPDATE households SET phone=0 WHERE character_id=?").run(a);
  for(const action of ["album","feed","timeline","share","delete","post-photo","people","mail","finder","unread","thread","arcade-board"])
    assert.throws(()=>call(a,action,b,{id}),{status:403});
  const calls=new PhoneCalls(db,()=>true,()=>{},()=>{});
  assert.throws(()=>calls.register(authenticateSession(db,players[0].sessionToken),a),{status:401});
  calls.close();
  db.prepare("UPDATE households SET phone=5 WHERE character_id=?").run(a);
  assert.equal(call(a,"album").photo.id,id);
  for(const action of ["arcade-board","arcade-start","arcade-finish"])
    assert.throws(()=>call(a,action,null,{game:"pearl"}),{status:403});
});

test("social posts preserve the audience at migration and recheck it before serving any full photo or preview",t=>{
  const {db,a,b,c,pair,call,when}=fixture(t);
  pair();
  const original=Buffer.alloc(1280*720*3,73);
  original[0]=216;
  const photo={frame:zstdCompressSync(original).toString("base64"),caption:"Morning",nonce:"hd"};
  for(const frame of ["not-valid","a".repeat(4*1024*1024+1),
    zstdCompressSync(original.subarray(1)).toString("base64"),
    zstdCompressSync(Buffer.alloc(original.length+1)).toString("base64")])
    assert.throws(()=>call(a,"post",null,{...photo,frame}),{status:400});
  call(a,"post",null,photo);
  db.exec("DELETE FROM phone_posts;DELETE FROM application_meta WHERE key='social_posts_v1'");
  installPhone(db);
  const post=call(b,"timeline").posts[0];
  assert.equal(post.audience,"friends");
  assert.equal(post.pixels,undefined);
  assert.equal(post.frame,undefined);
  assert.equal(call(c,"timeline").posts.length,0);
  assert.equal(call(b,"post-photo",null,{id:post.id}).pixels.length,230400);
  const get=(reader,id)=>call(reader,"post-photo",null,{id,full:true});
  assert.deepEqual(zstdDecompressSync(Buffer.from(get(b,post.id).frame,"base64")),original);
  assert.throws(()=>get(c,post.id),{status:404});
  assert.throws(()=>call(c,"post-delete",null,{id:post.id}),{status:404});
  call(a,"save",null,{...photo,nonce:"mine"});
  const saved=call(a,"album",null,{full:true}).photo;
  assert.equal(saved.shared,0);
  assert.deepEqual(zstdDecompressSync(Buffer.from(saved.frame,"base64")),original);
  call(a,"share",null,{id:saved.id,nonce:"publish",caption:"New address",audience:"everyone"},when+31000);
  const published=call(c,"timeline").posts[0];
  assert.equal(published.audience,"everyone");
  assert.deepEqual(zstdDecompressSync(Buffer.from(get(c,published.id).frame,"base64")),original);
  assert.equal(call(c,"timeline",null,{scope:"friends"}).posts.length,0);
  assert.throws(()=>call(c,"post-request",a,{id:post.id}),{status:409});
  call(c,"post-request",a,{id:published.id});
  assert.equal(call(c,"timeline").posts[0].relation,"sent");
  call(a,"status",null,{text:"Friends only",nonce:"friends"},when+32000);
  call(a,"status",null,{text:"All\nwelcome",nonce:"all",audience:"everyone"},when+38000);
  assert.throws(()=>call(a,"status",null,{text:"a",nonce:"spoof",audience:"public"}),{status:400});
  assert.equal(call(c,"timeline").posts.length,2);
  assert.equal(call(c,"timeline").posts[0].body,"All\nwelcome");
  assert.equal(call(b,"timeline").posts.length,4);
  assert.equal(call(b,"timeline",null,{scope:"mine"}).posts.length,0);
  call(a,"remove",b);
  assert.throws(()=>get(b,post.id),{status:404});
  assert.equal(call(b,"timeline").posts.length,2);
  call(a,"block",c);
  assert.equal(call(c,"timeline").posts.length,0);
  assert.throws(()=>get(c,published.id),{status:404});
  call(a,"post-delete",null,{id:published.id});
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM phone_photo_frames").get().n,1);
  for(let i=0;i<34;i++)call(a,"status",null,{text:"News "+i,nonce:"s"+i},when+44000+5000*i);
  const first=call(a,"timeline");
  assert.ok(first.more && first.posts.length===10);
  assert.ok(call(a,"timeline",null,{before:first.posts.at(-1).id}).posts[0].id<first.posts.at(-1).id);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM phone_posts WHERE photo IS NULL").get().n,32);
});

test("phone sockets isolate calls, require explicit consent and disconnect on block, hangup and session loss",{timeout:10000},async t=>{
  const {db,a,b,c,pair,players}=fixture(t);
  pair();
  const live=new LiveService(db,reg,1,1),server=createHttpServer(db,reg,live),rt=attachRealtime(server,db,live);
  const sockets=[];
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const url="127.0.0.1:"+server.address().port;
  const clients=await Promise.all(players.map(async({account,sessionToken})=>{
    const socket=new WebSocket("ws://"+url+"/v1/realtime");
    sockets.push(socket);
    const frames=[];
    socket.on("message",(data,binary)=>frames.push(binary?data:JSON.parse(String(data))));
    const wait=async type=>{
      while(true){
        const index=frames.findIndex(m=>type==="audio"?Buffer.isBuffer(m):m.type===type);
        if(index!==-1)return frames.splice(index,1)[0];
        await once(socket,"message");
      }
    };
    const send=(type,details={})=>socket.send(JSON.stringify({type,...details}));
    const post=async(action,peer,fields={})=>{
      const response=await fetch("http://"+url+"/v1/character/phone",{method:"POST",headers:{
        "Content-Type":"application/json",Authorization:"Bearer "+sessionToken
      },body:JSON.stringify({character:account.characterId,action,peer,...fields})});
      assert.equal(response.status,200);
      return response.json();
    };
    await once(socket,"open");
    send("auth",{token:sessionToken,phone:true,character:account.characterId});
    assert.deepEqual((await wait("phone.ready")).unread,{messages:0,mail:0});
    return {socket,send,post,wait,frames};
  }));
  const [aa,bb,cc]=clients;
  try{
    const message=await aa.post("send",b,{nonce:"1",text:"Dinner?"});
    assert.equal((await bb.wait("phone.update")).unread.messages,1);
    await bb.post("read",a,{id:message.messages[0].id});
    assert.equal((await bb.wait("phone.update")).unread.messages,0);
    cc.send("phone.dial",{peer:b});
    assert.equal((await cc.wait("error")).error.status,409);
    aa.send("phone.dial",{peer:b});
    const invitation=await bb.wait("phone.call");
    assert.equal(invitation.state,"incoming");
    const {id}=invitation;
    assert.equal((await aa.wait("phone.call")).state,"outgoing");
    const packet=Buffer.alloc(484,17);
    packet.writeUInt32LE(id);
    aa.socket.send(packet);
    for(const client of [aa,cc]){
      client.send("phone.answer",{id});
      assert.equal((await client.wait("error")).error.status,409);
    }
    bb.send("phone.answer",{id});
    for(const client of [aa,bb])assert.equal((await client.wait("phone.call")).state,"active");
    assert.ok(!bb.frames.some(Buffer.isBuffer));
    cc.socket.send(packet);
    aa.socket.send(Buffer.alloc(484));
    aa.socket.send(packet.subarray(0,480));
    aa.socket.send(packet);
    assert.deepEqual(await bb.wait("audio"),packet);
    bb.socket.send(packet);
    assert.deepEqual(await aa.wait("audio"),packet);
    bb.send("phone.pulse",{id});
    assert.equal((await bb.wait("phone.pulse")).id,id);
    assert.ok(!cc.frames.some(Buffer.isBuffer));
    bb.send("phone.hangup",{id});
    for(const client of [aa,bb])assert.equal((await client.wait("phone.end")).id,id);
    bb.send("phone.dial",{peer:a});
    const second=await aa.wait("phone.call");
    await bb.wait("phone.call");
    aa.send("phone.answer",{id:second.id});
    for(const client of [aa,bb])await client.wait("phone.call");
    aa.socket.send(packet);
    await aa.post("block",b);
    for(const client of [aa,bb])assert.equal((await client.wait("phone.end")).id,second.id);
    assert.ok(!bb.frames.some(Buffer.isBuffer));
    // Other users receive no payload, including after a stale session.
    db.prepare("DELETE FROM sessions WHERE character_id=?").run(c);
    cc.send("phone.dial",{peer:a});
    assert.equal((await cc.wait("error")).error.status,401);
  }finally{
    for(const s of sockets)s.terminate();
    await rt.close();
    live.stop();
    server.close();
  }
});

test("ring timeouts, duplicate logins, device loss and silent transport failures stop forwarding",t=>{
  const {db,a,b,pair,players,when}=fixture(t);
  pair();
  t.mock.timers.enable({apis:["setTimeout"]});
  const relay=new PhoneCalls(db,()=>true,(s,event)=>s.events.push(event),s=>s.frames++);
  const connect=({sessionToken})=>{
    const s={...authenticateSession(db,sessionToken),readyState:WebSocket.OPEN,bufferedAmount:0,events:[],frames:0};
    relay.register(s,s.account.characterId);
    return s;
  };
  const aa=connect(players[0]),bb=connect(players[1]);
  const dial=at=>{
    relay.signal(aa,{type:"phone.dial",peer:b},at);
    return aa.events.at(-1).id;
  };
  const answer=(id,at)=>relay.signal(bb,{type:"phone.answer",id},at);
  const packet=Buffer.alloc(484,128);
  const first=dial(when);
  t.mock.timers.tick(30001);
  assert.equal(aa.events.at(-1).reason,"No answer.");
  assert.throws(()=>answer(first,when+31000),{status:409});
  const second=dial(when+34000);
  relay.signal(bb,{type:"phone.hangup",id:second},when+34100);
  assert.equal(aa.events.at(-1).reason,"Call declined.");
  const third=dial(when+38000);
  const duplicate=connect(players[1]);
  assert.throws(()=>relay.signal(duplicate,{type:"phone.answer",id:third},when+39000),{status:409});
  answer(third,when+39000);
  packet.writeUInt32LE(third);
  relay.audio(duplicate,packet,when+39100);
  assert.equal(aa.frames,0);
  relay.disconnect(duplicate);
  bb.bufferedAmount=8192;
  relay.audio(aa,packet,when+39150);
  assert.equal(bb.frames,0);
  bb.bufferedAmount=0;
  relay.audio(aa,packet,when+39900);
  assert.equal(bb.frames,1);
  relay.audio(aa,packet,when+47000);
  assert.equal(bb.frames,1);
  assert.equal(bb.events.at(-1).type,"phone.end");
  const fourth=dial(when+48000);
  answer(fourth,when+48100);
  packet.writeUInt32LE(fourth);
  db.prepare("DELETE FROM sessions WHERE character_id=?").run(a);
  relay.audio(bb,packet,when+48200);
  assert.equal(aa.frames,0);
  assert.equal(bb.events.at(-1).type,"phone.end");
  relay.close();
});

test("Social attaches ordered album photos without publishing the album or duplicating frames",t=>{
  const {a,b,c,call,pair,when}=fixture(t);
  pair();
  const save=(owner,i)=>call(owner,"save",null,{pixels:Buffer.alloc(320*180*3,i).toString("base64"),nonce:"snap"+i,caption:"Day "+i},when+1100*i);
  for(let i=1;i<=7;i++)save(a,i);
  save(c,8);
  const picker=call(a,"album",null,{grid:true});
  assert.equal(picker.images.length,6);
  assert.equal(picker.more,true);
  assert.equal(call(a,"album",null,{grid:true,before:picker.images.at(-1).id}).images.length,1);
  assert.deepEqual(call(b,"album",null,{grid:true}).images,[]);
  const [one,two,three,four]=picker.images.map(row=>row.id);
  const injection=call(c,"album").photo.id;
  const submit=(photos,extra={})=>call(a,"status",null,{photos,text:"Market day",nonce:"status",...extra},when+10000);
  for(const bad of [[one,one],[one,two,three,four,5],["1"],null])
    assert.throws(()=>submit(bad),{status:400});
  assert.throws(()=>submit([one,injection]),{status:409});
  assert.equal(call(b,"timeline").posts.length,0);
  submit([two,one,three,four]);
  submit([two,one,three,four]);
  assert.throws(()=>submit([one,two,three,four]),{status:409});
  const posts=call(b,"timeline").posts;
  assert.equal(posts.length,1);
  const {id,photo,attached}=posts[0];
  assert.equal(attached,4);
  assert.equal(photo,two);
  const read=(person,index)=>call(person,"post-photo",null,{id,index,full:true}).pixels;
  assert.equal(read(b,0),picker.images[1].pixels);
  assert.equal(read(b,1),picker.images[0].pixels);
  assert.throws(()=>read(c,1),{status:404});
  assert.throws(()=>read(b,4),{status:400});
  assert.throws(()=>read(b,-1),{status:400});
  assert.equal(call(b,"feed").photo,null);
  call(a,"delete",null,{id:two});
  assert.equal(read(b,0),picker.images[0].pixels);
  call(b,"block",a);
  assert.throws(()=>read(b,0),{status:404});
  call(a,"post-delete",null,{id});
  assert.equal(call(a,"album").photo.id,one);
  call(a,"status",null,{text:"",photos:[one],nonce:"photoOnly",audience:"everyone"},when+16000);
  assert.equal(call(c,"timeline").posts[0].attached,1);
  call(a,"delete",null,{id:one});
  assert.equal(call(c,"timeline").posts.length,0);
});
