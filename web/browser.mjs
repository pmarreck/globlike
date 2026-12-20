import {spawn} from 'node:child_process'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import path from 'node:path'
import {pathToFileURL} from 'node:url'
fs.mkdirSync('zig-out/pages-qa',{recursive:true})
const profile=fs.mkdtempSync(path.resolve('zig-out/pages-qa/check-'))
const p=spawn('chromium',['--headless','--disable-gpu','--no-first-run','--disable-background-networking','--remote-debugging-pipe','--user-data-dir='+profile,'about:blank'],{stdio:['ignore','ignore','ignore','pipe','pipe']})
let id=0,buf=''
const callbacks=new Map()
const errors=[]
p.stdio[4].setEncoding('utf8').on('data',data=>{
 buf+=data
 while(buf.includes('\0')){
 const j=buf.indexOf('\0'),msg=JSON.parse(buf.slice(0,j))
 buf=buf.slice(j+1)
 if(msg.method==='Runtime.exceptionThrown' || (msg.method==='Runtime.consoleAPICalled' && msg.params.type==='error')) errors.push(msg.params)
 if(msg.method && waits.has(msg.method)){waits.get(msg.method)();waits.delete(msg.method)}
 if(callbacks.has(msg.id)){callbacks.get(msg.id)(msg);callbacks.delete(msg.id)}
 }
})
const send=(method,params={},sessionId)=>new Promise((resolve,reject)=>{
 const current=++id
 callbacks.set(current,m=>m.error?reject(Error(m.error.message)):resolve(m.result))
 p.stdio[3].write(JSON.stringify({id:current,method,params,sessionId})+'\0')
})
const input = process.argv[2] || 'docs/README.html'
const base = input.startsWith('https://') ? input : pathToFileURL(path.resolve(input)).href
const waits = new Map()
const waitFor = (what) => new Promise((resolve, reject) => {
  const timeout = setTimeout(() => reject(Error('No '+what)), 60000)
  waits.set(what, () => { clearTimeout(timeout); resolve() })
})
try {
  const {targetId} = await send('Target.createTarget',{url:'about:blank'})
  const {sessionId} = await send('Target.attachToTarget',{targetId,flatten:true})
  const dom = (m,a) => send(m,a,sessionId)
  const js = async expression => {
    const r = await dom('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true})
    if(r.exceptionDetails) throw Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text)
    return r.result.value
  }
  await dom('Page.enable')
  await dom('Runtime.enable')
  const screenshot = async name => fs.writeFileSync('zig-out/pages-qa/'+name+'.png',
    Buffer.from((await dom('Page.captureScreenshot')).data,'base64'))
  async function visit(hash='') {
    const ready=waitFor('Page.loadEventFired')
    await dom('Page.navigate',{url:base+hash})
    await ready
  }
  async function until(expression) {
    for(let i=0;i<100;i++){
      if(await js(expression)) return
      await new Promise(resolve=>setTimeout(resolve,60))
    }
    throw Error(expression+' failed: '+await js('document.body.innerText.slice(0,700)'))
  }
  const resize=(width,height)=>dom('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:1,mobile:width<=400})
  await resize(1366,960)
  await visit('#play')
  await until('document.querySelector(".count")?.innerText==="2 of 4 matched"')
  assert(await js('document.querySelector("#play").getBoundingClientRect().top<50'))
  assert(await js('JSON.parse(document.querySelector("#frontmatter").textContent).schema===1'))
  await js('scrollTo(0,0)')
  for (const [width,height] of [[1366,960],[3440,1440],[320,900],[390,844]]) {
    await resize(width,height)
    await until('document.documentElement.scrollWidth<=innerWidth')
    assert(await js('[...document.querySelectorAll("summary,a,button")].every(el=>getComputedStyle(el).cursor==="pointer")'))
    await screenshot('guide-'+width)
  }
  await dom('Emulation.setTouchEmulationEnabled',{enabled:true})
  const point=await js('(()=>{const el=document.querySelectorAll(".tools button")[1];el.scrollIntoView({block:"center"});const r=el.getBoundingClientRect();return {x:r.x+10,y:r.y+10}})()')
  await dom('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[point]})
  await dom('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]})
  await until('document.querySelector(".hit")?.textContent.includes("src/index.ts")')
  const edit=(id,v)=>js(`(()=>{const el=document.getElementById("${id}");el.value=${JSON.stringify(v)};el.dispatchEvent(new Event("input"))})()`)
  await edit('paths','in/π7.zig\nin/abc.zig')
  await edit('pattern','in/?[0-9].zig')
  await until('document.querySelector(".count")?.innerText==="1 of 2 matched"')
  await edit('pattern','%r{')
  await until('document.querySelector(".error")?.innerText.includes("unclosed")')
  await js('document.querySelector(".reset").focus()')
  for(const type of ['rawKeyDown','char','keyUp']) await dom('Input.dispatchKeyEvent',{type,text:type==='char'?'\r':'',key:'Enter',code:'Enter',windowsVirtualKeyCode:13})
  await until('document.querySelector(".hit")?.textContent.includes("src/index.ts")')
  await js(`document.querySelector('a[href="#c"]').click()`)
  await until('location.hash==="#c"')
  await js('history.back()')
  await until('location.hash==="#play"')
  await dom('Page.reload')
  await until('document.querySelector(".hit")?.textContent.includes("album/photo-2026")')
  await dom("Emulation.setPageScaleFactor",{pageScaleFactor:2})
  await js('document.querySelector("input[type=checkbox]").click()')
  await until('document.querySelector(".count")?.innerText==="3 of 4 matched"')
  await dom("Emulation.setPageScaleFactor",{pageScaleFactor:1})
  await dom("Page.addScriptToEvaluateOnNewDocument",{source:'window.Worker=class extends Worker { postMessage(data) { super.postMessage({...data, engine:new Uint8Array(0)}) } }'})
  const loaded=waitFor("Page.loadEventFired")
  await dom("Page.reload")
  await loaded
  await until('document.querySelector(".error")?.innerText.includes("WebAssembly")')
  await js('window.Worker=undefined;document.querySelector(".reset").click()')
  await until('document.querySelector(".error")?.innerText.includes("workers")')
  await dom('Emulation.setScriptExecutionDisabled',{value:true})
  const ready=waitFor('Page.loadEventFired')
  await dom('Page.reload')
  await ready
  await dom('Emulation.setScriptExecutionDisabled',{value:false})
  assert(await js('document.body.innerText.includes("Enable JavaScript")'))
  assert.deepEqual(errors,[])
  console.log('Browser checks passed',base)
} finally {
  p.kill()
  await new Promise(resolve=>p.once('exit',resolve))
  fs.rmSync(profile,{recursive:true,force:true})
}
