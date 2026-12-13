const el=id=>document.getElementById(id);
let key;
async function api(url,body){
  const r=await fetch(url,body?{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)}:{});
  if(r.status===401){
    el('login').hidden=false; el('dashboard').hidden=true;
    el('qr').removeAttribute('src'); el('items').replaceChildren();
    el('state').textContent='Sign in to your listener';
    throw Error(url==='/session'?'Check your access token.':'');
  }
  if(!r.ok)throw Error('Listener returned '+r.status+'. Please retry.');
  if(r.status!==204)return r.json();
}
function show(e){el('notice').textContent=e instanceof TypeError?'Cannot reach the listener. Check the PC and your network, then refresh.':e.message}
function element(tag,text){const n=document.createElement(tag);n.textContent=text;return n}
async function refresh(){
  const state=await api('/connection');
  el('groups').hidden=!!state.local && !state.canManage;
  el('alerts').hidden=el('logout').hidden=!!state.local;
  document.querySelector('header small').textContent=state.local?'PC LISTENER':'PRIVATE LISTENER';
  key=state.key;
  el('login').hidden=true;el('dashboard').hidden=false;
  el('state').textContent=state.connected?'WhatsApp connected':state.canPair?'Waiting for pairing':'Reconnecting to WhatsApp…';
  el('pair').hidden=!state.canPair;
  if(state.canPair)el('qr').src='/pair.png?t='+Date.now();
  else el('qr').removeAttribute('src');
  const list=await api('/assignments');
  const root=el('items'); root.replaceChildren();
  if(!list.length)root.textContent='No deadlines yet. Check your selected groups.';
  for(const a of list){
    const row=element('article','');
    row.append(element('b',a.course),element('h2',a.title),element('time',new Date(a.dueDateISO).toLocaleString()),element('p',a.notes));
    if(a.history?.length){
      const history=element('details','');
      history.append(element('summary','Announcement history'));
      for(const h of a.history)history.append(element('p',h.by+' · '+new Date(h.at).toLocaleString()+' → '+new Date(h.due).toLocaleString()));
      row.append(history);
    }
    root.append(row);
  }
}
el('login').onsubmit=async e=>{
  e.preventDefault();
  try {await api('/session',{token:el('token').value.trim()}); el('token').value='';el('notice').textContent='';await refresh()}catch(e){show(e)}
};
if(location.protocol==='https:' && 'serviceWorker' in navigator)navigator.serviceWorker.register('/sw.js').catch(show);
async function changePush(enable){
  if(!('PushManager' in window) || !('serviceWorker' in navigator))throw Error('Open the Home Screen app to use alerts.');
  if(enable && await Notification.requestPermission()!=='granted')throw Error('Allow notifications in Settings to continue.');
  const worker=await navigator.serviceWorker.ready;
  let sub=await worker.pushManager.getSubscription();
  if(enable){
    sub??=await worker.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:key});
    await api('/push',sub.toJSON());
    el('notice').textContent='Alerts enabled. A test notification was sent.';
  }else{
    if(sub){await sub.unsubscribe();await api('/push',{endpoint:sub.endpoint,remove:true})}
    el('notice').textContent='Alerts off on this device.';
  }
}
el('enable').onclick=()=>changePush(true).catch(show);
el('disable').onclick=()=>changePush(false).catch(show);
el('logout').onclick=async()=>{try{await api('/logout',{});location.reload()}catch(e){show(e)}};
el('refresh').onclick=()=>refresh().catch(show);
refresh().catch(show);
setInterval(()=>{if(!document.hidden&&el('login').hidden)refresh().catch(show)},15000);
document.addEventListener('visibilitychange',()=>{if(!document.hidden)refresh().catch(show)});
