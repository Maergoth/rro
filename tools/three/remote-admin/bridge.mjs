// A private, foreground Serve session. All host operations stay in ServerForm.
// The game port never serves this page and the bridge never reads its token.
import {createServer} from 'node:http'
import {execFile, spawn} from 'node:child_process'
import {promisify} from 'node:util'
import {readFileSync, existsSync} from 'node:fs'
import {join} from 'node:path'
import {createInterface} from 'node:readline'
import {setTimeout as sleep} from 'node:timers/promises'
import {once} from 'node:events'

const port=8443
const files=new Map([['/', ['index.html','text/html']], ['/app.css',['app.css','text/css']], ['/app.js',['app.js','text/javascript']]])
const mutations=new Set(['start','stop','announce','restart','cancel-restart','player-action'])
const refuse=message=>{throw new Error(message)}
export function command(body) {
  // Construct new objects so no unexpected or nested data crosses the IPC boundary.
  const action=body?.action
  const str=(key,max,required=false)=>{
    const v=body[key]??''
    if(typeof v!=='string'||v.length>max||required&&!v.trim())refuse('Check '+key+' and try again.')
    return v.trim()
  }
  const int=(key,min,max)=>{
    const v=body[key]
    if(!Number.isSafeInteger(v)||v<min||v>max)refuse('Choose '+key+' from '+min+' to '+max+'.')
    return v
  }
  switch(action){
    case 'status':case 'players':case 'start':case 'stop':case 'cancel-restart':return {action}
    case 'accounts':return {action,search:str('search',100),page:int('page',0,1000000)}
    case 'announce':return {action,message:str('message',240,true)}
    case 'restart':return {action,reason:str('reason',160),seconds:int('seconds',30,600)}
    case 'logs':
      if(!['server','hitches','startup'].includes(body.kind))refuse('Choose a log.')
      return {action,kind:body.kind}
    case 'player-action':{
      const operation=body.operation
      if(!['money','skills','respawn','kick','ban','unban'].includes(operation))refuse('Choose a player action.')
      const amount=operation==='money'?int('amount',1,100000000):operation==='skills'?int('amount',1,10000):0
      return {action,operation,id:str('id',128,['skills','respawn'].includes(operation)),
        accountId:str('accountId',128,true),amount,reason:str('reason',240)}
    }
    default:refuse('Unknown command.')
  }
}

export function privateServer({host,owner},dispatch) {
  const origin='https://'+host
  const assets=new Map([...files].map(([path,[name,type]])=>[path,[readFileSync(join(import.meta.dirname,name)),type]]))
  let pending=0,writing=false
  const server=createServer({maxHeaderSize:16384,headersTimeout:6000,requestTimeout:12000},async(req,res)=>{
    const h=req.headers
    res.setHeader('Cache-Control','no-store')
    res.setHeader('Content-Security-Policy',"default-src 'self'; base-uri 'none'; object-src 'none'; frame-ancestors 'none'; form-action 'none'")
    res.setHeader('X-Content-Type-Options','nosniff')
    res.setHeader('Referrer-Policy','no-referrer')
    res.setHeader('Cross-Origin-Resource-Policy','same-origin')
    const reply=(code,value)=>{
      if(!res.destroyed)res.writeHead(code,{'content-type':'application/json; charset=utf-8'}).end(JSON.stringify(value))
    }
    if(req.socket.remoteAddress!=='127.0.0.1'||!owner||h['tailscale-user-login']!==owner||
       h['tailscale-funnel-request']!==undefined||h.host!==host||
       (h['x-forwarded-host']!==undefined&&h['x-forwarded-host']!==host)||
       h.origin!==undefined&&h.origin!==origin)return reply(403,{error:'Private host access only.'})
    if(req.method==='GET'&&assets.has(req.url)){
      const [bytes,mime]=assets.get(req.url)
      return res.writeHead(200,{'content-type':mime+'; charset=utf-8'}).end(bytes)
    }
    if(req.url!=='/api'||req.method!=='POST')return reply(404,{error:'Unknown route.'})
    if(h.origin!==origin||h['x-rro-admin']!=='1'||h['content-type']?.split(';')[0].trim().toLowerCase()!=='application/json')
      return reply(403,{error:'Open this panel from its private address.'})
    if(pending>=8)return reply(429,{error:'The panel is busy. Try again shortly.'})
    let locked=false
    pending++
    try{
      let length=0
      const chunks=[]
      for await (const part of req){
        length+=part.length
        if(length>8192)return reply(413,{error:'Command too long.'})
        chunks.push(part)
      }
      let input
      try{input=command(JSON.parse(Buffer.concat(chunks).toString('utf8')))}
      catch(e){return reply(400,{error:e instanceof SyntaxError?'Invalid request.':e.message})}
      if(mutations.has(input.action)){
        if(writing)return reply(409,{error:'Another change is in progress.'})
        locked=writing=true
      }
      reply(200,await dispatch(input))
    }catch(e){reply(409,{error:e.message||'The launcher is unavailable.'})}
    finally{if(locked)writing=false;pending--}
  })
  server.maxConnections=24
  server.keepAliveTimeout=5000
  return server
}

export function identity(status) {
  const dns=status.Self?.DNSName?.replace(/\.$/,'').toLowerCase()
  const owner=status.User?.[status.Self?.UserID]?.LoginName
  if(status.BackendState!=='Running'||!dns||!/^[a-z0-9.-]+\.ts\.net$/.test(dns)||!owner||
    !/^[!-~]+$/.test(owner)||owner.includes(',')||status.Self.Tags?.length)
    refuse('Sign in to Tailscale on this laptop with your personal user account.')
  return {host:dns+':'+port,owner}
}

export function route(config,host,target) {
  config??={}
  const sections=[config,...Object.values(config.Foreground??{})]
  const found=sections.filter(c=>c.TCP?.[port]||Object.keys(c.Web??{}).some(k=>k.endsWith(':'+port)))
  if(sections.some(c=>Object.entries(c.AllowFunnel??{}).some(([k,v])=>v&&k.endsWith(':'+port))))
    refuse('Port 8443 is public. Disable Funnel on 8443 before enabling the panel.')
  if(!found.length)return false
  const entry=found[0].Web?.[host]?.Handlers?.['/']
  if(!target||found.length!==1||!found[0].TCP?.[port]?.HTTPS||entry?.Proxy?.replace(/\/$/,'')!==target)
    refuse('Port 8443 already has a different route. No settings were changed.')
  return true
}

export const encode=data=>Buffer.from(JSON.stringify(data)).toString('base64')
export const decode=line=>JSON.parse(Buffer.from(line,'base64').toString('utf8'))
const emit=data=>process.stdout.write(encode(data)+'\n')
async function launch() {
  let serve,server,id=0
  const requests=new Map()
  function close(error){
    if(serve)serve.kill()
    server?.closeAllConnections()
    server?.close()
    if(error)emit({error})
    process.exitCode=error?1:0
    process.stdin.destroy()
    for(const item of requests.values())clearTimeout(item.timer)
  }
  const pipe=createInterface({input:process.stdin})
  pipe.on('close',()=>{serve?.kill();process.exit(process.exitCode||0)})
  pipe.on('line',line=>{
    const data=decode(line)
    const entry=requests.get(data.id)
    if(!entry)return
    clearTimeout(entry.timer)
    requests.delete(data.id)
    if(data.error)entry.reject(new Error(data.error))
    else entry.resolve(data.data)
  })
  function send(body){
    return new Promise((resolve,reject)=>{
      const key=++id
      const timer=setTimeout(()=>{
        requests.delete(key)
        reject(new Error('No response from the launcher. Check status before retrying.'))
      },55000)
      requests.set(key,{resolve,reject,timer})
      emit({id:key,body})
    })
  }
  try{
    const exe=join(process.env.ProgramFiles,'Tailscale','tailscale.exe')
    if(!existsSync(exe))refuse('Install Tailscale on the host first.')
    async function query(...args){
      try{
        return JSON.parse((await promisify(execFile)(exe,[...args,'--json'],{
          timeout:7000,windowsHide:true,maxBuffer:16*1024*1024
        })).stdout)
      }catch{refuse('Check Tailscale on this laptop, then try Remote again.')}
    }
    const account=identity(await query('status'))
    const profile=join(import.meta.dirname,'owner.json')
    if(process.argv[2]!=='--enable'||existsSync(profile)){
      const saved=JSON.parse(readFileSync(profile,'utf8'))
      if(saved.host!==account.host||saved.owner!==account.owner)
        refuse('Tailscale identity changed. Disable Remote and enable it again to confirm the new host.')
    }
    const config=()=>query('serve','status')
    route(await config(),account.host)
    server=privateServer(account,send)
    server.listen(0,'127.0.0.1')
    await once(server,'listening')
    const target='http://127.0.0.1:'+server.address().port
    // Without --bg the Tailscale route is scoped to this child process.
    serve=spawn(exe,['serve','--https='+port,'--yes',target],{windowsHide:true,stdio:'ignore'})
    await once(serve,'spawn')
    for(let i=0;i<25;i++){
      await sleep(400)
      if(serve.exitCode!==null||serve.signalCode!==null)break
      if(!route(await config(),account.host,target))continue
      if(serve.exitCode!==null||serve.signalCode!==null)break
      emit({ready:'https://'+account.host+'/',owner:account.owner})
      serve.once('exit',()=>close('Tailscale Serve stopped. Check the connection and retry Remote.'))
      return
    }
    refuse('Tailscale Serve could not start. Check private HTTPS and port 8443.')
  }catch(e){close(e.message)}
}
if(import.meta.main)await launch()
