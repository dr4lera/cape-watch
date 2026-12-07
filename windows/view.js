const byId=id=>document.getElementById(id);
let tab='guides', current;
function el(name,text,className) {
  const node=document.createElement(name);
  if (text) node.textContent=text;
  if (className) node.className=className;
  return node;
}
function render(data) {
  current=data;
  byId('status').textContent=data.status;
  byId('refresh').disabled=data.busy;
  byId('refresh').textContent=data.busy?'Checking…':'↻ Refresh';
  byId('alerts').checked=data.alerts;
  byId('login').checked=data.login;
  const stories=tab==='guides'?data.guides:data.items.filter(item=>tab==='activity'||item.kind!=='wave');
  const cards=byId('cards'); cards.replaceChildren();
  if (!stories.length) cards.append(el('p','No updates yet. Refresh to check the feeds.','empty'));
  for (const item of stories) {
    const card=el('article',null,'card');
    const metadata=el('div',null,'meta');
    metadata.append(el('span',item.kind),el('small',item.source));
    const source=el('button','Open source ↗','source');
    source.addEventListener('click',()=>window.cape.source(item.url));
    card.append(metadata,el('h2',item.title),el('p',item.detail));
    if (item.guide) card.append(el('small',Date.now()>=Date.parse('2027-01-01T08:00:00Z')?'Claim window ended':'Claim by December 31, 2026','deadline'));
    card.append(source); cards.append(card);
  }
}
document.querySelectorAll('[data-tab]').forEach(button=>button.onclick=()=>{
  tab=button.dataset.tab;
  document.querySelectorAll('[data-tab]').forEach(other=>other.setAttribute('aria-pressed',String(other===button)));
  if (current) render(current);
});
byId('refresh').onclick=()=>window.cape.refresh();
byId('alerts').onchange=event=>window.cape.alerts(event.target.checked);
byId('login').onchange=event=>window.cape.login(event.target.checked);
window.cape.subscribe(render);
window.cape.state().then(render);
