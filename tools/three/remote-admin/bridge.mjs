// A foreground Serve or Funnel session. All host operations stay in ServerForm.
// The game port never serves this page and the bridge never reads its token.
import {randomBytes,scrypt,timingSafeEqual} from 'node:crypto'
import {createServer} from 'node:http'
import {execFile, spawn} from 'node:child_process'
import {promisify} from 'node:util'
import {readFileSync, existsSync} from 'node:fs'
import {join} from 'node:path'
import {createInterface} from 'node:readline'
import {setTimeout as sleep} from 'node:timers/promises'
import {once} from 'node:events'

const privatePort=8443, browserPort=10000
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

const idleMs=15*60*1000, lifetimeMs=8*60*60*1000
const passwordKey=promisify(scrypt)
async function derive(password,salt) {
  return passwordKey(password,salt,32,{N:131072,r:8,p:1,maxmem:160*1024*1024})
}

// Called only for initial setup through the inherited launcher pipe. The browser
// cannot register an administrator or change the login.
export async function browserLogin(username,password) {
  if(typeof username!=='string'||!username.trim()||username.length>64||
     typeof password!=='string'||password.trim().length<16||password.length>128)
    refuse('Set a username and a separate password of 16 to 128 characters on the laptop.')
  const salt=randomBytes(16)
  const hash=await derive(password,salt)
  return {mode:'browser',username:username.trim(),salt:salt.toString('hex'),hash:hash.toString('hex')}
}

function browserSessions(profile,now) {
  if(!profile.host.endsWith(':'+browserPort)||typeof profile.username!=='string'||
    !profile.username.trim()||profile.username.length>64||typeof profile.salt!=='string'||
    !/^[a-f0-9]{32}$/.test(profile.salt)||typeof profile.hash!=='string'||!/^[a-f0-9]{64}$/.test(profile.hash))
    refuse('Browser login settings are incomplete. Disable Remote and set up a new password.')
  const salt=Buffer.from(profile.salt,'hex'), expected=Buffer.from(profile.hash,'hex')
  const sessions=new Map()
  let checking=false, attempts=[]
  function expire(){
    for(const [key,s] of sessions)if(now()>=s.until||now()-s.active>=idleMs)sessions.delete(key)
  }
  return {
    async login(input,headers,reply){
      // Bound both the per-client guesses and overall CPU/RAM even if the
      // reverse proxy does not provide a client address.
      const from=headers['x-forwarded-for']?.split(',').at(-1).trim().slice(0,64)||'proxy'
      const time=now()
      attempts=attempts.filter(a=>time-a.at<300000)
      if(checking||attempts.filter(a=>a.from===from).length>=5||
        attempts.filter(a=>time-a.at<60000).length>=20)
        return reply(429,{error:'Sign-in paused. Try again in a few minutes.'})
      attempts.push({at:time,from})
      const bad=()=>reply(401,{error:'Incorrect username or password.'})
      if(typeof input?.password!=='string'||input.password.length>128)return bad()
      checking=true
      try{
        const hash=await derive(input.password,salt)
        if(!timingSafeEqual(hash,expected)||input.username!==profile.username)return bad()
      }catch{return reply(503,{error:'Sign-in temporarily unavailable.'})}
      finally{checking=false}
      attempts=attempts.filter(a=>a.from!==from)
      expire()
      if(sessions.size>=12)sessions.delete(sessions.keys().next().value)
      const token=randomBytes(32).toString('base64url')
      sessions.set(token,{until:now()+lifetimeMs,active:now()})
      return reply(200,{token,idleMs,lifetimeMs})
    },
    allow(headers,logout=false){
      expire()
      const token=/^Bearer ([A-Za-z0-9_-]{43})$/.exec(headers.authorization??'')?.[1]
      const session=sessions.get(token)
      if(!session)return false
      if(logout)sessions.delete(token)
      else if(headers['x-rro-active']==='1')session.active=now()
      return true
    }
  }
}

export function dashboardServer(profile,dispatch,now=Date.now) {
  const {host,owner}=profile
  const browser=profile.mode==='browser'
  if(!owner||!browser&&((profile.mode??'private')!=='private'||!host.endsWith(':'+privatePort)))
    refuse('Invalid dashboard profile. Configure Remote again.')
  const auth=browser?browserSessions(profile,now):null
  const origin='https://'+host
  const assets=new Map([...files].map(([path,[name,type]])=>{
    let content=readFileSync(join(import.meta.dirname,name),'utf8')
    if(browser&&path==='/')content=content.replace('<html lang="en">','<html lang="en" data-browser-login>')
    return [path,[Buffer.from(content),type]]
  }))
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
    if(req.socket.remoteAddress!=='127.0.0.1'||h.host!==host||
       !browser&&(h['tailscale-user-login']!==owner||h['tailscale-funnel-request']!==undefined)||
       h['x-forwarded-host']!==undefined&&h['x-forwarded-host']!==host||
       h['x-forwarded-proto']!==undefined&&h['x-forwarded-proto']!=='https'||
       h.origin!==undefined&&h.origin!==origin)return reply(403,{error:'Access denied.'})
    if(req.method==='GET'&&assets.has(req.url)){
      const [bytes,mime]=assets.get(req.url)
      return res.writeHead(200,{'content-type':mime+'; charset=utf-8'}).end(bytes)
    }
    const login=browser&&req.url==='/login', logout=browser&&req.url==='/logout'
    if(req.method!=='POST'||(!login&&!logout&&req.url!=='/api'))return reply(404,{error:'Unknown route.'})
    if(h.origin!==origin||h['x-rro-admin']!=='1'||h['content-type']?.split(';')[0].trim().toLowerCase()!=='application/json')
      return reply(403,{error:'Open the dashboard from the link on the host.'})
    if(logout){
      auth.allow(h,true)
      return reply(200,{signedOut:true})
    }
    const unauthorized=()=>reply(401,{error:'Sign in to continue.'})
    if(auth&&!login&&!auth.allow(h))return unauthorized()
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
      try{input=JSON.parse(Buffer.concat(chunks).toString('utf8'))}
      catch{return reply(400,{error:'Invalid request.'})}
      if(login)return await auth.login(input,h,reply)
      if(auth&&!auth.allow(h))return unauthorized()
      try{input=command(input)}
      catch(e){return reply(400,{error:e.message})}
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

export function identity(status,browser=false) {
  const dns=status.Self?.DNSName?.replace(/\.$/,'').toLowerCase()
  const owner=status.User?.[status.Self?.UserID]?.LoginName
  if(status.BackendState!=='Running'||!dns||!/^[a-z0-9.-]+\.ts\.net$/.test(dns)||!owner||
    !/^[!-~]+$/.test(owner)||owner.includes(',')||status.Self.Tags?.length)
    refuse('Sign in to Tailscale on this laptop with your personal user account.')
  return {host:dns+':'+(browser?browserPort:privatePort),owner}
}

export function route(config,host,target) {
  config??={}
  const port=Number(host.split(':').at(-1))
  const browser=port===browserPort
  if(!browser&&port!==privatePort)refuse('Unsupported dashboard port.')
  const sections=[config,...Object.values(config.Foreground??{})]
  const onPort=key=>key.endsWith(':'+port)
  const found=sections.filter(c=>c.TCP?.[port]||Object.keys(c.Web??{}).some(onPort))
  const publicRoutes=sections.flatMap(c=>Object.entries(c.AllowFunnel??{}).filter(([key,on])=>on&&onPort(key)))
  if(!browser&&publicRoutes.length)refuse('Port 8443 is public. Disable Funnel on 8443 before enabling the private panel.')
  if(!found.length&&!publicRoutes.length)return false
  const entry=found[0]?.Web?.[host]?.Handlers?.['/']
  if(!target||found.length!==1||!found[0].TCP?.[port]?.HTTPS||entry?.Proxy?.replace(/\/$/,'')!==target||
    (browser&&(publicRoutes.length!==1||publicRoutes[0][0]!==host)))
    refuse('Port '+port+' has a different route. Check Tailscale on this laptop.')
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
  const setup=process.argv[2]==='--browser'?Promise.withResolvers():null
  if(setup)setTimeout(()=>setup.resolve(null),15000).unref()
  pipe.on('close',()=>{serve?.kill();process.exit(process.exitCode||0)})
  pipe.on('line',line=>{
    const data=decode(line)
    if(setup&&data.setup){setup.resolve(data.setup);return}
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
    const profile=join(import.meta.dirname,'owner.json')
    const saved=existsSync(profile)?JSON.parse(readFileSync(profile,'utf8')):null
    if(process.argv[2]==='--resume'&&!saved)refuse('Set up Remote on the laptop first.')
    if(setup&&saved)refuse('Disable the current dashboard before changing access.')
    const browser=!!setup||saved?.mode==='browser'
    const port=browser?browserPort:privatePort
    const account=identity(await query('status'),browser)
    if(saved&&(saved.host!==account.host||saved.owner!==account.owner))
      refuse('Tailscale identity changed. Disable Remote and enable it again to confirm the new host.')
    let settings=saved??account
    if(setup){
      const credentials=await setup.promise
      if(!credentials)refuse('Browser setup timed out. Open Remote and try again.')
      settings={...account,...await browserLogin(credentials.username,credentials.password)}
      credentials.password=''
    }
    const config=()=>query('serve','status')
    route(await config(),account.host)
    server=dashboardServer(settings,send)
    server.listen(0,'127.0.0.1')
    await once(server,'listening')
    const target='http://127.0.0.1:'+server.address().port
    // Without --bg the Tailscale route is scoped to this child process.
    serve=spawn(exe,[browser?'funnel':'serve','--https='+port,'--yes',target],{windowsHide:true,stdio:'ignore'})
    await once(serve,'spawn')
    for(let i=0;i<25;i++){
      await sleep(400)
      if(serve.exitCode!==null||serve.signalCode!==null)break
      if(!route(await config(),account.host,target))continue
      if(serve.exitCode!==null||serve.signalCode!==null)break
      emit({ready:'https://'+account.host+'/',profile:settings})
      serve.once('exit',()=>close('Tailscale stopped hosting the dashboard. Check the connection and retry Remote.'))
      return
    }
    refuse('Tailscale could not start the dashboard. Check HTTPS and port '+port+'.')
  }catch(e){close(e.message)}
}
if(import.meta.main)await launch()
