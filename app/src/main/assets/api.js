(() => {
 const cfg=window.AANGAN_CONFIG||{};const base=(cfg.url||'').replace(/\/$/,'');const online=/^https:\/\/[a-z0-9.-]+$/i.test(base)&&!!cfg.key;
 let session=null;try{session=JSON.parse(localStorage.getItem('aangan.session')||'null')}catch{}
 const put=s=>{session=s; if(s)localStorage.setItem('aangan.session',JSON.stringify(s));else localStorage.removeItem('aangan.session')};
 async function raw(path,{method='GET',body,token=session?.access_token,headers={}}={}){
  const h={apikey:cfg.key,...(token?{Authorization:'Bearer '+token}:{}),...headers}; if(body!==undefined&&!(body instanceof Blob))h['Content-Type']='application/json';
  const controller=new AbortController();const timer=setTimeout(()=>controller.abort(),body instanceof Blob?45000:18000);let r;try{r=await fetch(base+path,{method,headers:h,signal:controller.signal,body:body===undefined?undefined:body instanceof Blob?body:JSON.stringify(body)})}catch(e){throw Error(e.name==='AbortError'?'Connection timed out. Please try again.':'Network unavailable. Check your internet connection.')}finally{clearTimeout(timer)}const t=await r.text();let data;try{data=JSON.parse(t)}catch{data=t}if(!r.ok)throw Error(data?.message||data?.msg||data?.error_description||data?.error||`Request failed (${r.status})`);return data;
 }
 function storeAuth(s){if(s?.access_token){s.expires_at=Date.now()/1000+(s.expires_in||3600);put(s)}return s}
 let refreshPending=null;async function refresh(){if(!session||session.expires_at>Date.now()/1000+60)return;if(!refreshPending)refreshPending=(async()=>{try{storeAuth(await raw('/auth/v1/token?grant_type=refresh_token',{method:'POST',body:{refresh_token:session.refresh_token},token:null}))}catch(e){if(!/Network unavailable|timed out/.test(e.message)){put(null);throw Error('Session expired. Sign in again.')}throw e}finally{refreshPending=null}})();return refreshPending}
 async function rest(path,opts={}){await refresh();return raw('/rest/v1/'+path,opts)}
 const rpc=(name,body={})=>rest('rpc/'+name,{method:'POST',body});
 async function signIn(email,password){return storeAuth(await raw('/auth/v1/token?grant_type=password',{method:'POST',body:{email,password},token:null}))}
 async function signUp(email,password){return storeAuth(await raw('/auth/v1/signup',{method:'POST',body:{email,password},token:null}))}
 const oauthKey='aangan.google.pkce.v1', callbackUrl='com.aangan.rent://auth/callback';
 const b64url=bytes=>btoa(String.fromCharCode(...bytes)).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');
 async function googleAuthorize(){
  if(!online)throw Error('Google sign-in requires the online app.');
  const verifier=b64url(crypto.getRandomValues(new Uint8Array(32)));
  const challenge=b64url(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(verifier))));
  localStorage.setItem(oauthKey,JSON.stringify({verifier,created:Date.now()}));
  const u=new URL(base+'/auth/v1/authorize');u.searchParams.set('provider','google');u.searchParams.set('redirect_to',callbackUrl);u.searchParams.set('code_challenge',challenge);u.searchParams.set('code_challenge_method','s256');u.searchParams.set('prompt','select_account');
  return u.href;
 }
 async function googleComplete(value){
  const u=new URL(value);
  if(u.protocol!=='com.aangan.rent:'||u.host!=='auth'||u.pathname!=='/callback'||u.username||u.password||u.hash)throw Error('Invalid Google sign-in return.');
  let pending;try{pending=JSON.parse(localStorage.getItem(oauthKey)||'null')}catch{}
  if(!pending||!/^[A-Za-z0-9_-]{43}$/.test(pending.verifier)||!Number.isFinite(pending.created)||Date.now()-pending.created>15*60*1000)throw Error('Google sign-in expired. Start again.');
  if(u.searchParams.has('error')){localStorage.removeItem(oauthKey);throw Error('Google sign-in was cancelled or unavailable. Try again.')}
  const code=u.searchParams.get('code');if(!code||code.length>2048)throw Error('Google sign-in did not return an authorization code.');
  localStorage.removeItem(oauthKey);
  const result=await raw('/auth/v1/token?grant_type=pkce',{method:'POST',body:{auth_code:code,code_verifier:pending.verifier},token:null});
  if(!result?.access_token||!result?.refresh_token||!result?.user?.id)throw Error('Google sign-in could not create a session.');
  return storeAuth(result);
 }
 async function signOut(){localStorage.removeItem(oauthKey);try{if(session)await raw('/auth/v1/logout',{method:'POST'})}finally{put(null)}}
 async function upload(file){await refresh();if(!session)throw Error('Sign in first');if(!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>5*1024*1024)throw Error('Use JPG, PNG or WebP under 5 MB.');const ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'}[file.type];const path=session.user.id+'/'+(crypto.randomUUID?crypto.randomUUID():Date.now())+'.'+ext;await raw('/storage/v1/object/property-photos/'+path,{method:'POST',body:file,headers:{'Content-Type':file.type}});return base+'/storage/v1/object/public/property-photos/'+path}
 window.AAPI={online,rest,rpc,signIn,signUp,signOut,upload,refresh,googleAuthorize,googleComplete,get user(){return session?.user||null}};
})();
