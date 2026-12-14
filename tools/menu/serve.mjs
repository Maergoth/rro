import {createServer} from "node:http";
import {createReadStream,existsSync} from "node:fs";
const root=new URL("../../",import.meta.url);
const host="127.0.0.1",port=4977;
createServer((req,res)=>{
  const page=["/","/docs/menu/","/docs/menu/index.html"].includes(req.url);
  const bank=/^\/apps\/client-godot\/assets\/sound\/guests\/[mf][123]\.bank$/.test(req.url);
  if(req.method!=="GET" || !(page||bank) || ![host+":"+port,"localhost:"+port].includes(req.headers.host)){
    res.writeHead(404).end();
    return;
  }
  const path=new URL(page?"docs/menu/index.html":req.url.slice(1),root);
  if(!existsSync(path)){res.writeHead(404).end();return}
  res.writeHead(200,{"Content-Type":page?"text/html; charset=utf-8":"application/octet-stream","Cache-Control":"no-cache"});
  createReadStream(path).on("error",()=>res.destroy()).pipe(res);
}).listen(port,host,()=>console.log("Menu and voice files available at http://"+host+":"+port+"/docs/menu/"));
