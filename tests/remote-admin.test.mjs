import test from 'node:test'
import assert from 'node:assert/strict'
import {request} from 'node:http'
import {once} from 'node:events'
import {identity,route,privateServer,command,encode,decode} from '../tools/three/remote-admin/bridge.mjs'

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

async function client(t, dispatch) {
  const server=privateServer({host,owner},dispatch)
  server.listen(0,'127.0.0.1')
  await once(server,'listening')
  t.after(()=>{server.closeAllConnections();server.close()})
  return (input,{method='POST',path='/api',headers={}}={})=>new Promise((resolve,reject)=>{
    const h={host,'tailscale-user-login':owner,origin:'https://'+host,'content-type':'application/json','x-rro-admin':'1',...headers}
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
  for(const operation of ['money','skills','kick','ban','unban','respawn']){
    const grant=command({action:'player-action',operation,amount:354,id:'character',accountId:'account'})
    assert.equal(grant.amount,['money','skills'].includes(operation)?354:0)
  }
  for(const bad of [{action:'restart',seconds:601},{action:'restart',seconds:'60'},{action:'announce',message:' '},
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
