import test from 'node:test'
import assert from 'node:assert/strict'
import {request} from 'node:http'
import {once} from 'node:events'
import {identity,route,browserLogin,dashboardServer,command,encode,decode} from '../tools/three/remote-admin/bridge.mjs'

const host='laptop.example.ts.net:8443',owner='test@example.com'
const world={BackendState:'Running',Self:{UserID:8,DNSName:'Laptop.example.ts.net.'},User:{8:{LoginName:owner}}}
const proxy='http://127.0.0.1:12345'
const serving={TCP:{8443:{HTTPS:true}},Web:{[host]:{Handlers:{'/':{Proxy:proxy}}}}}
const existing={TCP:{443:{HTTPS:true}},AllowFunnel:{'laptop.example.ts.net:443':true}}
test('dashboard binds to the signed-in host, preserves the public world and refuses conflicting routes',()=>{
  assert.deepEqual(identity(world),{host,owner})
  for(const update of [{User:{}},{Self:{...world.Self,Tags:['tag:server']}},{BackendState:'Stopped'}])
    assert.throws(()=>identity({...world,...update}))
  assert.equal(route(null,host),false)
  assert.equal(route(existing,host),false)
  assert.equal(route({...existing,Foreground:{one:serving}},host,proxy),true)
  assert.throws(()=>route(serving,host))
  assert.throws(()=>route({...serving,AllowFunnel:{[host]:true}},host,proxy))
  assert.throws(()=>route({...existing,Foreground:{one:serving}},host,proxy+'0'))
  assert.throws(()=>route({...serving,Foreground:{duplicate:serving}},host,proxy))
})

async function client(t, dispatch, profile={host,owner}, now) {
  const server=dashboardServer(profile,dispatch,now)
  const identityHeaders=profile.mode==='browser'?{'tailscale-funnel-request':'?1'}:{'tailscale-user-login':owner}
  server.listen(0,'127.0.0.1')
  await once(server,'listening')
  t.after(()=>{server.closeAllConnections();server.close()})
  return (input,{method='POST',path='/api',headers={}}={})=>new Promise((resolve,reject)=>{
    const h={host:profile.host,...identityHeaders,origin:'https://'+profile.host,'content-type':'application/json','x-rro-admin':'1',...headers}
    for(const key in h)if(h[key]===null)delete h[key]
    const req=request({hostname:'127.0.0.1',port:server.address().port,method,path,headers:h},res=>{
      let text=''
      res.setEncoding('utf8').on('data',s=>text+=s).on('end',()=>resolve({code:res.statusCode,text,headers:res.headers}))
    })
    req.on('error',reject).end(typeof input==='string'?input:JSON.stringify(input))
  })
}
test('only the three local assets load and every action requires owner, exact origin and custom header',async t=>{
  let count=0
  const call=await client(t,()=>{count++;return {running:true}})
  for(const path of ['/','/app.js','/app.css']){
    const res=await call(undefined,{method:'GET',path,headers:{origin:null}})
    assert.equal(res.code,200)
    assert.match(res.headers['content-security-policy'],/frame-ancestors 'none'/)
    assert.equal(res.headers['cache-control'],'no-store')
    assert.doesNotMatch(res.text,/x-rro-control-token|rro-control\.token|owner\.json/)
    assert.equal((await call(undefined,{method:'GET',path,headers:{'tailscale-user-login':null}})).code,403)
  }
  for(const path of ['/owner.json','/bridge.mjs','/v1/local-admin/players','/../world/config.json','/api'])
    assert.equal((await call(undefined,{method:'GET',path})).code,404)
  for(const headers of [{host:'wrong.ts.net:8443'},{'x-forwarded-host':'attacker.test'},{'tailscale-user-login':'other@example.com'},
    {'tailscale-user-login':null},{'tailscale-funnel-request':'?1'},{origin:null},{origin:'https://example.com'},
    {'content-type':'text/plain'},{'x-rro-admin':null}]){
    assert.equal((await call({action:'stop'},{headers})).code,403)
  }
  assert.equal((await call('{')).code,400)
  assert.equal((await call('x'.repeat(9000))).code,413)
  assert.equal((await call({action:'restart',seconds:0})).code,400)
  assert.equal(count,0)
  assert.deepEqual(JSON.parse((await call({action:'status'})).text),{running:true})
  assert.equal(count,1)
})
test('remote commands keep all administration operations, Unicode, numeric units and no arbitrary locations',()=>{
  for(const action of ['status','players','cancel-restart','stop','start'])
    assert.deepEqual(command({action,path:'C:/server',url:'example.com'}),{action})
  const restart={action:'restart',seconds:600,reason:'Café 🍜'}
  assert.deepEqual(decode(encode(command(restart))),restart)
  assert.equal(command({action:'accounts',page:1,search:'  Alicia  '}).search,'Alicia')
  for(const kind of ['server','startup','hitches'])assert.equal(command({action:'logs',kind}).kind,kind)
  for(const operation of ['money','skills','kick','ban','unban','respawn','bring-car']){
    const grant=command({action:'player-action',operation,amount:354,id:'character',accountId:'account'})
    assert.equal(grant.amount,['money','skills'].includes(operation)?354:0)
  }
  for(const bad of [{action:'player-action',operation:'bring-car',accountId:'a'},
    {action:'restart',seconds:601},{action:'restart',seconds:'60'},{action:'announce',message:' '},
    {action:'accounts',page:-1},{action:'logs',kind:'../config.json'},{action:'run'},{action:'player-action',operation:'admin'},
    {action:'player-action',operation:'money',accountId:'a',amount:-1},{action:'player-action',operation:'skills',id:'x',accountId:'a',amount:10001}])
    assert.throws(()=>command(bad))
})
test('second write cannot race a save, status remains readable and command errors release the lock',async t=>{
  const started=Promise.withResolvers(),finish=Promise.withResolvers()
  const call=await client(t,async({action})=>{
    if(action==='stop'){started.resolve();await finish.promise;throw new Error('Still saving')}
    return {message:action}
  })
  const stop=call({action:'stop'})
  await started.promise
  assert.equal((await call({action:'start'})).code,409)
  assert.equal((await call({action:'status'})).code,200)
  finish.resolve()
  assert.equal(JSON.parse((await stop).text).error,'Still saving')
  assert.equal((await call({action:'start'})).code,200)
})

test('browser access needs its own verified public route and never changes an existing route',()=>{
  const browser=identity(world,true)
  const name='laptop.example.ts.net:10000'
  assert.deepEqual(browser,{host:name,owner})
  const config={TCP:{10000:{HTTPS:true}},Web:{[name]:{Handlers:{'/':{Proxy:proxy}}}},AllowFunnel:{[name]:true}}
  assert.equal(route(existing,name),false)
  assert.equal(route({...existing,Foreground:{pub:config}},name,proxy),true)
  assert.throws(()=>route(config,name))
  assert.throws(()=>route({...config,AllowFunnel:{}},name,proxy))
  assert.throws(()=>route({...config,AllowFunnel:{'stranger.ts.net:10000':true}},name,proxy))
  assert.throws(()=>route(config,name,proxy+'0'))
  assert.throws(()=>dashboardServer(browser,()=>{}))
  assert.throws(()=>dashboardServer({...browser,mode:'browser',username:'user'},()=>{}))
  assert.throws(()=>dashboardServer({host,owner,mode:'browser'},()=>{}))
})

const login={username:'lab-admin',password:'Test fixture · one use only'}
const loginPath={path:'/login'}
test('public sign-in guards the full admin API, including requests from the host’s tailnet',async t=>{
  const privateCall=await client(t,()=>assert.fail('private login'))
  assert.equal((await privateCall(login,loginPath)).code,404)
  assert.doesNotMatch((await privateCall(undefined,{method:'GET',path:'/'})).text,/data-browser-login/)
  for(const [u,p] of [[' ',login.password],[login.username,'short'],[login.username,'a'.repeat(129)]])
    await assert.rejects(browserLogin(u,p))
  const settings={...identity(world,true),...await browserLogin(login.username,login.password)}
  assert.equal(JSON.stringify(settings).includes(login.password),false)
  const calls=[]
  const call=await client(t,body=>{calls.push(body);return {running:true}},decode(encode(settings)))
  const home=await call(undefined,{method:'GET',path:'/',headers:{origin:null}})
  assert.equal(home.code,200)
  assert.match(home.text,/<html lang="en" data-browser-login>/)
  assert.match(home.text,/up to 8 hours, even when idle/)
  for(const secret of [owner,login.username,login.password,settings.hash,settings.salt])
    assert.equal(home.text.includes(secret),false)
  assert.equal((await call(undefined,{method:'GET',path:'/owner.json'})).code,404)
  for(const headers of [{origin:null},{origin:'https://'+host},{'x-rro-admin':null},{'x-forwarded-proto':'http'},
    {'x-forwarded-host':host},{host},{'content-type':'text/plain'}])
    assert.equal((await call(login,{...loginPath,headers})).code,403)
  for(const headers of [{},{'tailscale-user-login':owner,'tailscale-funnel-request':null},{authorization:'Bearer fake'}])
    assert.equal((await call({action:'stop'},{headers})).code,401)
  for(const bad of [{...login,password:'incorrect'},{...login,username:'wrong'}]){
    const result=await call(bad,loginPath)
    assert.equal(result.code,401)
    assert.equal(JSON.parse(result.text).error,'Incorrect username or password.')
  }
  const result=await call(login,loginPath)
  assert.equal(result.code,200)
  assert.equal(result.headers['cache-control'],'no-store')
  assert.equal(result.headers['set-cookie'],undefined)
  const {token}=JSON.parse(result.text)
  assert.match(token,/^[A-Za-z0-9_-]{43}$/)
  const headers={authorization:'Bearer '+token}
  assert.equal((await call({action:'players'},{headers:{cookie:'session='+token}})).code,401)
  assert.equal((await call({action:'start'},{headers:{...headers,origin:'https://example.com'}})).code,403)
  assert.equal(calls.length,0)
  for(const body of [{action:'status'},{action:'players'},{action:'restart',seconds:60,reason:'Patch'}]){
    assert.equal((await call(body,{headers})).code,200)
    assert.deepEqual(calls.at(-1),body)
  }
  assert.equal((await call({},{path:'/logout',headers})).code,200)
  assert.equal((await call({action:'stop'},{headers})).code,401)
  assert.equal(calls.length,3)
})

test('bad attempts are limited and idle and polling sessions last until the fixed eight-hour limit',async t=>{
  let time=0
  const settings={...identity(world,true),...await browserLogin(login.username,login.password)}
  const call=await client(t,()=>({running:true}),settings,()=>time)
  for(let i=0;i<5;i++)assert.equal((await call({},loginPath)).code,401)
  assert.equal((await call(login,loginPath)).code,429)
  time+=300000
  const start=async()=>{
    const session=JSON.parse((await call(login,loginPath)).text)
    assert.equal(session.idleMs,undefined)
    assert.equal(session.lifetimeMs,8*3600000)
    return {authorization:'Bearer '+session.token}
  }
  const idle=await start(), polling=await start()
  assert.notEqual(polling.authorization,idle.authorization)
  const poll=async headers=>(await call({action:'status'},{headers})).code
  // A hidden tab stops polling. Its first request can come hours later.
  for(let minutes=5;minutes<480;minutes+=5){
    time+=5*60000
    assert.equal(await poll(polling),200)
  }
  time+=5*60000-1
  assert.equal(await poll(idle),200)
  assert.equal(await poll(polling),200)
  time++
  assert.equal(await poll(idle),401)
  assert.equal(await poll(polling),401)
})
