const {contextBridge,ipcRenderer}=require('electron');
contextBridge.exposeInMainWorld('cape',{
  state:()=>ipcRenderer.invoke('state'),
  subscribe:callback=>ipcRenderer.on('state',(_,data)=>callback(data)),
  refresh:()=>ipcRenderer.invoke('refresh'),
  alerts:value=>ipcRenderer.invoke('alerts',value),
  login:value=>ipcRenderer.invoke('login',value),
  source:url=>ipcRenderer.invoke('source',url)
});
