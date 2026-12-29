'use strict';
const { createHash, createHmac, createCipheriv, createDecipheriv, randomBytes, timingSafeEqual } = require('node:crypto');
const dns = require('node:dns/promises');
const https = require('node:https');
const net = require('node:net');
const market = require('./kashier_market');
const { assertSupabaseAdmin } = require('./common');

const EVENT_NAME = 'sale.adjustment.created';
const TABLE = 'kashier_sale_event_subscriptions';
const denied = new net.BlockList();
for (const [address, prefix] of [['0.0.0.0',8],['10.0.0.0',8],['100.64.0.0',10],['127.0.0.0',8],['169.254.0.0',16],['172.16.0.0',12],['192.0.0.0',24],['192.0.2.0',24],['192.168.0.0',16],['198.18.0.0',15],['198.51.100.0',24],['203.0.113.0',24],['224.0.0.0',3]]) denied.addSubnet(address,prefix,'ipv4');
const publicV6 = new net.BlockList();
publicV6.addSubnet('2000::',3,'ipv6');
for (const [address,prefix] of [['2001::',23],['2001:db8::',32],['2002::',16],['3fff::',20]]) denied.addSubnet(address,prefix,'ipv6');
const db = () => assertSupabaseAdmin();
async function run(query) { const {data,error}=await query;if(error)throw error;return data; }
const now = () => new Date().toISOString();
const idHash = value => createHash('sha256').update(value).digest('hex');
function publicAddress(address,family) {
  if (family===4) return net.isIP(address)===4&&!denied.check(address,'ipv4');
  return family===6&&net.isIP(address)===6&&publicV6.check(address,'ipv6')&&!denied.check(address,'ipv6');
}
function callbackUrl(raw) {
  const url=new URL(String(raw||''));
  if(url.protocol!=='https:'||url.username||url.password||url.hash||(url.port&&url.port!=='443')||net.isIP(url.hostname.replace(/^\[|\]$/g,''))||url.href.length>2048)throw Error('Invalid HTTPS callback.');
  return url;
}
function secretKey(secret) {
  if(typeof secret!=='string'||!/^whsec_[A-Za-z0-9+/]+={0,2}$/.test(secret))throw Error('Invalid webhook secret.');
  const key=Buffer.from(secret.slice(6),'base64');
  if(key.length<24||key.length>64)throw Error('Invalid webhook secret.');
  return key;
}
function encryptionKey(){
  const source=process.env.KASHIER_EVENT_ENCRYPTION_KEY||process.env.SUPABASE_SERVICE_ROLE_KEY||process.env.SUPABASE_SERVICE_ROLE;
  if(!source)throw Error('Event encryption unavailable.');
  return createHmac('sha256',source).update('kashier-sale-events-v1').digest();
}
function seal(secret,id){const iv=randomBytes(12);const cipher=createCipheriv('aes-256-gcm',encryptionKey(),iv);cipher.setAAD(Buffer.from(id));const value=Buffer.concat([cipher.update(secret,'utf8'),cipher.final()]);return [iv,cipher.getAuthTag(),value].map(x=>x.toString('base64')).join('.');}
function unseal(encrypted,id){const [iv,tag,value]=encrypted.split('.').map(x=>Buffer.from(x,'base64'));const cipher=createDecipheriv('aes-256-gcm',encryptionKey(),iv);cipher.setAAD(Buffer.from(id));cipher.setAuthTag(tag);return Buffer.concat([cipher.update(value),cipher.final()]).toString('utf8');}
function headers(id,eventId,secret,body,timestamp=String(Math.floor(Date.now()/1000))){
  const signature=createHmac('sha256',secretKey(secret)).update(eventId+'.'+timestamp+'.').update(body).digest('base64');
  return {'Content-Type':'application/json','Content-Length':Buffer.byteLength(body),'webhook-id':eventId,'webhook-timestamp':timestamp,'webhook-signature':'v1,'+signature,'X-MCP-Subscription-Id':id};
}
async function send(urlString,id,secret,event,eventId){
  const url=callbackUrl(urlString);
  const addresses=await dns.lookup(url.hostname,{all:true,verbatim:true});
  if(!addresses.length||addresses.some(x=>!publicAddress(x.address,x.family)))throw Error('Callback address unavailable.');
  const pinned=addresses[0],body=JSON.stringify(event);
  return new Promise((resolve,reject)=>{
    const request=https.request(url,{method:'POST',agent:false,family:pinned.family,lookup:(_host,options,cb)=>options.all?cb(null,[pinned]):cb(null,pinned.address,pinned.family),headers:headers(id,eventId,secret,body),timeout:10000},response=>{
      let result='';response.setEncoding('utf8');
      response.on('data',chunk=>{result+=chunk;if(result.length>8192)request.destroy(Error('Callback response too large.'));});
      response.on('end',()=>resolve({status:response.statusCode,body:result}));
      response.on('error',reject);
    });
    request.on('timeout',()=>request.destroy(Error('Callback timed out.')));
    request.on('error',reject);
    request.end(body);
  });
}
async function subscribe(phone,owner,params){
  const store=await market.requirePosStore(phone);
  if(!owner||typeof owner!=='string'||owner.length>200||params?.name!==EVENT_NAME||Object.keys(params.arguments||{}).length||params.delivery?.mode!=='webhook')throw Error('Invalid event subscription.');
  const url=callbackUrl(params.delivery.url).href,secret=params.delivery.secret;secretKey(secret);
  const id='sub_'+idHash(JSON.stringify([store.phone,owner,url,EVENT_NAME]));
  const existing=await run(db().from(TABLE).select('*').eq('id',id).maybeSingle());
  if(!existing||Date.parse(existing.expires_at)<=Date.now()||unseal(existing.secret_encrypted,id)!==secret){
    const challenge=randomBytes(24).toString('hex');
    const result=await send(url,id,secret,{type:'verification',challenge},'verify_'+randomBytes(16).toString('hex'));
    let echoed;try{echoed=JSON.parse(result.body).challenge;}catch{}
    if(result.status<200||result.status>=300||typeof echoed!=='string'||echoed.length!==challenge.length||!timingSafeEqual(Buffer.from(echoed),Buffer.from(challenge)))throw Error('Callback challenge failed.');
  }
  const expiration=new Date(Date.now()+7*86400000).toISOString();
  const values={id,merchant_phone:store.phone,owner_id:owner,callback_url:url,secret_encrypted:seal(secret,id),expires_at:expiration};
  if(!existing) await run(db().from(TABLE).insert({...values,cursor_at:now()}));
  else await run(db().from(TABLE).update(values).eq('id',id));
  return {id,refreshBefore:expiration,cursor:null,truncated:false};
}
async function unsubscribe(phone,owner,id){
  const store=await market.requirePosStore(phone);
  if(typeof id!=='string'||!/^sub_[a-f0-9]{64}$/.test(id))throw Error('Invalid subscription.');
  await run(db().from(TABLE).delete().eq('id',id).eq('merchant_phone',store.phone).eq('owner_id',owner));
  return {};
}
function eventPayload(row){
  const data={invoiceNo:String(row.sale_id).replace(/[^A-Za-z0-9]/g,'').slice(-8).toUpperCase(),eventType:row.event_type,cashierName:row.cashier_name,amountDelta:Number(row.amount_delta),oldTotal:Number(row.before_data?.total||0),newTotal:Number(row.after_data?.total||0)};
  return {eventId:'evt_'+idHash(row.merchant_phone+':'+row.id),name:EVENT_NAME,timestamp:row.created_at,data,cursor:null};
}
let running=false;
async function dispatch(){
  if(running)return;running=true;
  try{
    const subs=await run(db().from(TABLE).select('*').gt('expires_at',now()).lte('next_attempt',now()).limit(100));
    for(const sub of subs||[]){
      // A database lease prevents two workers from sending the same pending event simultaneously.
      const leased=await run(db().from(TABLE).update({next_attempt:new Date(Date.now()+30000).toISOString()}).eq('id',sub.id).eq('next_attempt',sub.next_attempt).select('id'));
      if(!leased?.length)continue;
      try{
        let query=db().from('kashier_sale_events').select('*').eq('merchant_phone',sub.merchant_phone);
        query=sub.cursor_id?query.or('created_at.gt.'+sub.cursor_at+',and(created_at.eq.'+sub.cursor_at+',id.gt.'+sub.cursor_id+')'):query.gt('created_at',sub.cursor_at);
        const events=await run(query.order('created_at').order('id').limit(1));
        const row=events?.[0];
        if(!row){await run(db().from(TABLE).update({next_attempt:now(),retry_count:0}).eq('id',sub.id));continue;}
        const event=eventPayload(row);
        const result=await send(sub.callback_url,sub.id,unseal(sub.secret_encrypted,sub.id),event,event.eventId);
        if(result.status===410){await run(db().from(TABLE).delete().eq('id',sub.id));continue;}
        if(result.status<200||result.status>=300)throw Error('Callback delivery failed.');
        await run(db().from(TABLE).update({cursor_at:row.created_at,cursor_id:row.id,next_attempt:now(),retry_count:0}).eq('id',sub.id));
      }catch{
        const attempts=Math.min(20,sub.retry_count+1);
        await run(db().from(TABLE).update({retry_count:attempts,next_attempt:new Date(Date.now()+Math.min(900000,1000*Math.pow(2,attempts+2))).toISOString()}).eq('id',sub.id));
      }
    }
  }catch(error){if(!/schema cache|does not exist|could not find/i.test(String(error?.message)))console.error('Sale event dispatch unavailable.');}
  finally{running=false;}
}
function start(){const timer=setInterval(()=>void dispatch(),15000);timer.unref();void dispatch();}
module.exports={EVENT_NAME,publicAddress,headers,eventPayload,subscribe,unsubscribe,dispatch,start};
