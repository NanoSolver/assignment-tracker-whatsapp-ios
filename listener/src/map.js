const el=id=>document.getElementById(id), node=(tag,text)=>Object.assign(document.createElement(tag),{textContent:text});
let data, draft, batch;
async function api(action='status',body){
 const r=await fetch('/map/'+action,body?{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)}:{});
 if(!r.headers.get('content-type')?.includes('json'))throw Error('Request failed. Check file size and listener.');
 const x=await r.json();if(!r.ok)throw Error(x.error);return x;
}
window.onunhandledrejection=e=>alert(e.reason.message);
function groups(){
 const list=el('groups');list.replaceChildren();
 const matches=data.groups.filter(g=>[g.name,g.parent,g.id].join(' ').toLowerCase().includes(el('search').value.toLowerCase()));
 for(const parent of [...new Set(matches.map(g=>g.parent||'Groups'))].sort()){
 list.append(node('strong',parent));
 for(const g of matches.filter(g=>(g.parent||'Groups')===parent)){
 const l=node('label',''), c=node('input','');c.type='checkbox';c.checked=draft.has(g.id);
 c.onchange=()=>{if(c.checked)draft.add(g.id);else draft.delete(g.id);el('saved').textContent='Unsaved changes'};
 l.append(c,g.name,node('small',g.id));list.append(l);
 }}
 if(!matches.length)list.append('No matches. If WhatsApp just connected, refresh this page.');
}
function people(){
 const p=el('people');p.replaceChildren();
 for(const [key,name] of Object.entries(data.senders)){
 const id=key.split('|')[0];if(!data.selected.includes(id))continue;
 const row=node('div',''), input=node('input',''), b=node('button','Save');
 input.placeholder='Teacher name or blank';input.value=data.teachers[key]||'';
 b.onclick=async()=>{data=await api('teacher',{key,value:input.value});b.textContent='Saved'};
 input.oninput=()=>b.textContent='Save';
 row.append(node('strong',name),node('small',(data.groups.find(g=>g.id===id)?.name||id)+' · '+key.slice(id.length+1)),input,' ',b);p.append(row);
 }
 if(!p.children.length)p.append('Senders appear after a message arrives or you preview an export.');
}
function render(){
 draft=new Set(data.selected);groups();people();el('group').replaceChildren(...data.selected.map(id=>new Option(data.groups.find(g=>g.id===id)?.name||id,id)));el('send').disabled=true;
}
el('search').oninput=groups;
el('save').onclick=async()=>{data=await api('select',{ids:[...draft]});render();el('saved').textContent='Saved '+draft.size+' groups'};
el('reload').onclick=async()=>{data=await api();people()};
el('start').value=new Date(Date.now()-30*86400000).toISOString().slice(0,10);
el('form').onchange=()=>el('send').disabled=true;
el('form').onsubmit=async e=>{e.preventDefault();batch={group:el('group').value,order:el('order').value,start:el('start').value,raw:await el('file').files[0].text()};
 const {count}=await api('import',batch);el('preview').textContent=count+' messages before deduplication. Confirm teachers below first. Analysis sends selected messages to your AI provider and may incur charges.';data=await api();people();el('send').disabled=false};
el('send').onclick=async()=>{el('send').disabled=true;await api('import',{...batch,confirm:true});el('preview').textContent='Queued. Sync on iPhone when processing finishes.'};
async function refresh(){const x=await api();if(!data){data=x;render()}el('status').textContent=x.pending+' pending · '+x.failed+' failed'}
refresh();setInterval(refresh,5000);
