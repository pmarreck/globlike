{
  const read = id => document.getElementById(id).textContent
  const app = Elm.Main.init({node:document.getElementById('demo'),flags:JSON.parse(read('examples'))})
  let engine, url, dispose
  function run(request) {
    dispose?.()
    if (request.cancel) return
    const respond = data => app.ports.response.send({...data,id:request.id})
    try {
      engine ??= Uint8Array.from(atob(read('engine')),c => c.charCodeAt(0))
      url ??= URL.createObjectURL(new Blob([read('worker')],{type:'text/javascript'}))
      const worker = new Worker(url)
      const finish = data => { stop(); respond(data) }
      const timer = setTimeout(() => finish({error:'Three-second limit reached. Try fewer paths.'}),3000)
      function stop() {
        clearTimeout(timer)
        worker.terminate()
      }
      dispose = stop
      worker.onmessage = event => finish(event.data)
      worker.onerror = () => finish({error:'Browser worker unavailable.'})
      worker.postMessage({...request,engine})
    } catch {
      dispose?.()
      respond({error:'Enable browser workers to run the matcher.'})
    }
  }
  app.ports.request.subscribe(run)
  addEventListener('pagehide',event => {
    if (event.persisted) return
    dispose?.()
    if (url) URL.revokeObjectURL(url)
    app.ports.request.unsubscribe(run)
  })
}
