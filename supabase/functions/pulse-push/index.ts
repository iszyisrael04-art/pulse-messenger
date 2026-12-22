import { createClient } from 'npm:@supabase/supabase-js@2.99.1';
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json','Cache-Control':'no-store'}});
const b64url=(v:Uint8Array)=>btoa(String.fromCharCode(...v)).replaceAll('+','-').replaceAll('/','_').replaceAll('=','');
const encode=(v:unknown)=>b64url(new TextEncoder().encode(JSON.stringify(v)));
async function googleToken(sa:Record<string,string>){
 const now=Math.floor(Date.now()/1000),head=encode({alg:'RS256',typ:'JWT'}),body=encode({iss:sa.client_email,scope:'https://www.googleapis.com/auth/firebase.messaging',aud:'https://oauth2.googleapis.com/token',iat:now,exp:now+3600});
 const pem=sa.private_key.replace(/-----[^-]+-----/g,'').replace(/\s/g,'');
 const key=await crypto.subtle.importKey('pkcs8',Uint8Array.from(atob(pem),c=>c.charCodeAt(0)),{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['sign']);
 const sig=await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,new TextEncoder().encode(head+'.'+body));
 const r=await fetch('https://oauth2.googleapis.com/token',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:head+'.'+body+'.'+b64url(new Uint8Array(sig))})});
 if(!r.ok)throw Error('FCM authentication failed');return(await r.json()).access_token as string;
}
async function send(db:any,project:string,bearer:string,token:string,title:string,body:string,data:Record<string,string>){
 const r=await fetch('https://fcm.googleapis.com/v1/projects/'+project+'/messages:send',{method:'POST',headers:{Authorization:'Bearer '+bearer,'Content-Type':'application/json'},body:JSON.stringify({message:{token,notification:{title,body},data,android:{priority:'high',notification:{channel_id:'pulse_messages',icon:'ic_pulse_notification'}},apns:{payload:{aps:{sound:'default'}}}}})});
 if(r.ok){await r.body?.cancel();return true;}
 const detail=await r.json().catch(()=>({}));await r.body?.cancel();
 if(detail?.error?.details?.some((d:any)=>d.errorCode==='UNREGISTERED')){await db.rpc('pulse_push_invalid',{p_token:token});return false;}
 throw Error('FCM send failed');
}
Deno.serve(async req=>{
 if(req.method!=='POST')return json({error:'POST required'},405);
 const service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
 if(!service||req.headers.get('Authorization')!=='Bearer '+service)return json({error:'Unauthorized'},401);
 const raw=Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');
 if(!raw)return json({error:'Firebase server service account not configured'},503);
 try{
  const sa=JSON.parse(raw);if(!sa.project_id||!sa.client_email||!sa.private_key)throw Error('Invalid Firebase service account');
  const bearer=await googleToken(sa),db=createClient(Deno.env.get('SUPABASE_URL')!,service,{auth:{persistSession:false}});
  const [messages,activity]=await Promise.all([db.rpc('pulse_push_claim'),db.rpc('pulse_push_activity_claim')]);
  if(messages.error||activity.error)throw Error('Queue unavailable');
  let sent=0,failed=0;
  for(const job of messages.data??[]){
   let ok=true;const allowed=await db.rpc('pulse_push_allowed',{p_message:job.message_id,p_recipient:job.recipient_id});
   if(allowed.error)ok=false;
   else if(allowed.data===true)for(const token of job.tokens??[]){try{if(await send(db,sa.project_id,bearer,token,'Pulse','You have a new message.',{type:'message',message_id:String(job.message_id)}))sent++;}catch{ok=false;failed++;}}
   const done=await db.rpc('pulse_push_finish',{p_id:job.id,p_success:ok});if(done.error)failed++;
  }
  const copy:Record<string,string>={like:'Someone liked your post.',comment:'Someone commented on your post.',follow:'You have a new follower.','follow_request':'You have a new follow request.','mention_post':'Someone mentioned you in a post.','mention_comment':'Someone mentioned you in a comment.','community_tag':'You were mentioned in a community.',publish:'Someone you follow shared a new post.'};
  for(const job of activity.data??[]){
   let ok=true;for(const token of job.tokens??[]){try{if(await send(db,sa.project_id,bearer,token,'Pulse activity',copy[job.kind]??'You have a new activity update.',{type:'activity',activity_id:String(job.event_id),kind:String(job.kind)}))sent++;}catch{ok=false;failed++;}}
   const done=await db.rpc('pulse_push_activity_finish',{p_id:job.id,p_success:ok});if(done.error)failed++;
  }
  return json({message_jobs:messages.data?.length??0,activity_jobs:activity.data?.length??0,sent,failed});
 }catch{return json({error:'Push dispatcher failed. Check Firebase service account and Supabase logs.'},502);}
});
