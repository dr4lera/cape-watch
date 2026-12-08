const {app,BrowserWindow,Tray,Menu,Notification,ipcMain,shell,powerMonitor,net} = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const {guides,feeds} = require('./feeds.cjs');
const interval = 3*60*60*1000;
const appID = 'CapeWatch.Java';
const backgroundArg = '--background';
const startup = {path:process.execPath,args:[backgroundArg]};
const icon = path.join(__dirname,'icon.ico');
let win, tray, file, lastCheck = 0, busy = false, quitting = false;
let state = {items:[], seen:[], initialized:[], alerts:true, status:'Waiting for first check'};
const activeNotifications = new Set();
function save() {
  try { fs.writeFileSync(file+'.tmp',JSON.stringify(state)); fs.renameSync(file+'.tmp',file); }
  catch (error) { console.error('Cape Watch preferences:',error.message); }
}
function publicState() { return {items:state.items,alerts:state.alerts,status:state.status,busy,guides,login:app.getLoginItemSettings(startup).openAtLogin}; }
function updateUI() { if (win && !win.isDestroyed()) win.webContents.send('state',publicState()); }
function notify(title, source, url) {
  if (!Notification.isSupported()) return;
  const note = new Notification({title,body:source+' · Click to open the source',icon});
  activeNotifications.add(note);
  note.on('click',()=>shell.openExternal(url).catch(console.error));
  note.once('close',()=>activeNotifications.delete(note));
  note.show();
}
async function refresh() {
  if (busy) return;
  busy=true; lastCheck=Date.now(); updateUI();
  try {
    const prior = new Map(state.items.map(item=>[item.id,item]));
    const seen = new Set(state.seen);
    const initialized = new Set(state.initialized);
    const results = await Promise.allSettled(feeds.map(async ([name,url,parse])=>{
      const response = await net.fetch(url,{signal:AbortSignal.timeout(25000),cache:'no-store'});
      if (!response.ok) throw new Error(name+' returned '+response.status);
      const body = await response.text();
      if (body.length>15e6) throw new Error('Feed exceeds size limit');
      const items = parse(body);
      if (!items.length) throw new Error('No cape entries');
      return {name,items};
    }));
    const online=[], notices=[];
    for (const result of results) {
      if (result.status!=='fulfilled') continue;
      const {name,items}=result.value; online.push(name);
      for (const item of items) {
        if (initialized.has(name) && !seen.has(item.id) && item.kind!=='wave') notices.push(item);
        prior.set(item.id,item); seen.add(item.id);
      }
      initialized.add(name);
    }
    state.items=[...prior.values()].sort((a,b)=>(b.date||'').localeCompare(a.date||'')).slice(0,100);
    state.seen=[...seen].slice(-10000); state.initialized=[...initialized];
    state.status=online.length?online.join(' + ')+' checked at '+new Date().toLocaleTimeString([],{hour:'numeric',minute:'2-digit'}):'Feeds unavailable · showing saved items';
    save();
    if (state.alerts) {
      const links = new Set();
      for (const item of notices) {
        if (links.has(item.url)) continue;
        links.add(item.url); notify(item.title,item.source,item.url);
        if (links.size===4) break;
      }
    }
  } finally { busy=false; updateUI(); }
}
function show() {
  if (!win) {
    win=new BrowserWindow({width:780,height:590,minWidth:590,minHeight:460,title:'Cape Watch',icon,
      backgroundColor:'#111b32',backgroundMaterial:'mica',autoHideMenuBar:true,
      webPreferences:{preload:path.join(__dirname,'preload.cjs'),sandbox:true,contextIsolation:true,nodeIntegration:false}});
    win.webContents.setWindowOpenHandler(()=>({action:'deny'}));
    win.webContents.on('will-navigate',event=>event.preventDefault());
    win.on('close',event=>{if (!quitting) {event.preventDefault();win.hide();}});
    win.loadFile('index.html');
  }
  win.show(); win.focus();
}
if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance',show);
  app.on('before-quit',()=>{quitting=true;});
  app.on('window-all-closed',()=>{});
  app.setAppUserModelId(appID);
  app.whenReady().then(()=>{
    if (process.platform==='win32') {
      const shortcut=path.join(process.env.APPDATA,'Microsoft','Windows','Start Menu','Programs','Cape Watch.lnk');
      if (!shell.writeShortcutLink(shortcut,'create',{target:process.execPath,icon,iconIndex:0,appUserModelId:appID,description:'Cape Watch'})) {
        console.error('Could not register the Cape Watch Start menu shortcut.');
      }
    }
    file=path.join(app.getPath('userData'),'tracker.json');
    try {state={...state,...JSON.parse(fs.readFileSync(file,'utf8'))};} catch {}
    tray=new Tray(icon); tray.setToolTip('Cape Watch');
    tray.setContextMenu(Menu.buildFromTemplate([
      {label:'Open Cape Watch',click:show},{label:'Refresh capes',click:refresh},
      {label:'Send test alert',click:()=>notify('Cape Watch is ready','Minecraft',guides[0].url)},
      {type:'separator'},{role:'quit',label:'Quit Cape Watch'}
    ]));
    tray.on('click',show);
    ipcMain.handle('state',publicState);
    ipcMain.handle('refresh',refresh);
    ipcMain.handle('alerts',(_,value)=>{state.alerts=value===true;save();updateUI();});
    ipcMain.handle('login',(_,value)=>{app.setLoginItemSettings({...startup,openAtLogin:value===true,enabled:value===true});updateUI();});
    ipcMain.handle('source',(_,url)=>{
      if ([...state.items,...guides].some(item=>item.url===url && new URL(url).protocol==='https:')) return shell.openExternal(url);
    });
    const due=()=>{if (Date.now()-lastCheck>=interval) void refresh();};
    setInterval(due,60000); powerMonitor.on('resume',due);
    if (!process.argv.includes(backgroundArg)) show();
    void refresh();
  });
}
