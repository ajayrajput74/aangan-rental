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
 async function signUp(email,password,account_type){return storeAuth(await raw('/auth/v1/signup',{method:'POST',body:{email,password,data:{account_type:account_type==='owner'?'owner':'customer'}},token:null}))}
 async function signOut(){try{if(session)await raw('/auth/v1/logout',{method:'POST'})}finally{put(null)}}
 async function upload(file){await refresh();if(!session)throw Error('Sign in first');if(!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>5*1024*1024)throw Error('Use JPG, PNG or WebP under 5 MB.');const ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'}[file.type];const path=session.user.id+'/'+(crypto.randomUUID?crypto.randomUUID():Date.now())+'.'+ext;await raw('/storage/v1/object/property-photos/'+path,{method:'POST',body:file,headers:{'Content-Type':file.type}});return base+'/storage/v1/object/public/property-photos/'+path}
 window.AAPI={online,rest,rpc,signIn,signUp,signOut,upload,refresh,get user(){return session?.user||null}};
})();
