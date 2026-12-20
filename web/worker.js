onmessage = async ({data:{engine,pattern,paths,fold}}) => {
  try {
    const bytes = new TextEncoder().encode(pattern + '\n' + paths)
    if (bytes.length > 16384) return postMessage({error:'Input exceeds 16 KiB of UTF-8.'})
    const {instance:{exports:m}} = await WebAssembly.instantiate(engine)
    new Uint8Array(m.memory.buffer,m.buffer(),bytes.length).set(bytes)
    const length = m.classify(bytes.length,fold)
    const output = new Uint8Array(m.memory.buffer,m.results(),length || paths.split('\n').length)
    postMessage(length ? {error:new TextDecoder().decode(output)} : {matches:Array.from(output,Boolean)})
  } catch {
    postMessage({error:'Could not run WebAssembly. Check browser permissions or try a smaller pattern.'})
  }
}
