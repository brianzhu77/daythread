// Tests of ui-proxy.mjs: a target server and the proxy in front of it, both on 127.0.0.1 and on ports the system picks.
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import http from 'node:http'
import net from 'node:net'
import { after, test } from 'node:test'
import { setTimeout as sleep } from 'node:timers/promises'
import { fileURLToPath } from 'node:url'

const proxyFile = fileURLToPath(new URL('./ui-proxy.mjs', import.meta.url))
const cleanups = []
after(async () => {
  for (const clean of cleanups.reverse()) await clean()
})

const freePort = () =>
  new Promise(resolve => {
    const probe = net.createServer().listen(0, '127.0.0.1', () => {
      const { port } = probe.address()
      probe.close(() => resolve(port))
    })
  })

// A target that records what reaches it and answers `answerAfter` milliseconds late.
async function startTarget(answerAfter = 0) {
  const received = []
  const answered = []
  const server = http.createServer((request, reply) => {
    received.push(`${request.method} ${request.url}`)
    setTimeout(() => {
      answered.push(Date.now())
      reply.end('target')
    }, answerAfter)
  })
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  cleanups.push(
    () =>
      new Promise(resolve => {
        server.closeAllConnections()
        server.close(resolve)
      }),
  )
  return { port: server.address().port, received, answered }
}

async function startProxy(targetPort, held, milliseconds) {
  const port = await freePort()
  const child = spawn(
    process.execPath,
    ['--no-warnings', proxyFile, String(port), String(targetPort), held, String(milliseconds)],
    { stdio: ['ignore', 'ignore', 'inherit'] },
  )
  cleanups.push(() => {
    child.kill()
  })
  for (let tries = 0; tries < 100; tries += 1) {
    const reply = await get(port, '/proxy/count?path=/ready').catch(() => null)
    if (reply) return port
    await sleep(50)
  }
  throw new Error('the proxy did not start')
}

function request(port, method, path, body) {
  return new Promise((resolve, reject) => {
    const out = http.request({ host: '127.0.0.1', port, method, path }, answer => {
      const chunks = []
      answer.on('data', chunk => chunks.push(chunk))
      answer.on('end', () => resolve({ status: answer.statusCode, text: Buffer.concat(chunks).toString() }))
    })
    out.on('error', reject)
    out.end(body)
  })
}
const get = (port, path) => request(port, 'GET', path)
const post = (port, path) => request(port, 'POST', path, '{}')

// Sends a POST and destroys its socket after `after` milliseconds.
function postAndGoAway(port, path, after) {
  const out = http.request({ host: '127.0.0.1', port, method: 'POST', path })
  out.on('error', () => {})
  out.end('{}')
  return sleep(after).then(() => out.destroy())
}

function rawExchange(port, text) {
  return new Promise((resolve, reject) => {
    const socket = net.connect(port, '127.0.0.1', () => socket.write(text))
    let received = ''
    socket.on('data', chunk => {
      received += chunk
    })
    socket.on('close', () => resolve(received))
    socket.on('error', reject)
  })
}

test('a held POST is answered late and counted', async () => {
  const target = await startTarget()
  const proxy = await startProxy(target.port, '/api/v1/commands', 500)
  const started = Date.now()
  const reply = await post(proxy, '/api/v1/commands')
  assert.equal(reply.status, 200)
  assert.equal(reply.text, 'target')
  assert.ok(Date.now() - started >= 500, 'answered before the hold ended')
  assert.equal((await get(proxy, '/proxy/count?path=/api/v1/commands')).text, '1')
})

test('idle answers at once when nothing is held', async () => {
  const target = await startTarget()
  const proxy = await startProxy(target.port, '/api/v1/commands', 500)
  const started = Date.now()
  const reply = await get(proxy, '/proxy/idle')
  assert.equal(reply.status, 200)
  assert.equal(reply.text, 'idle')
  assert.ok(Date.now() - started < 500)
  assert.deepEqual(target.received, [], 'idle was passed on')
})

test('idle waits for a held POST to be answered and for a quiet second since it was received', async () => {
  const target = await startTarget()
  const proxy = await startProxy(target.port, '/api/v1/commands', 300)
  const started = Date.now()
  const held = post(proxy, '/api/v1/commands')
  await sleep(50)
  const reply = await get(proxy, '/proxy/idle')
  assert.equal(reply.status, 200)
  assert.equal(reply.text, 'idle')
  assert.ok(Date.now() - started >= 1000, 'idle answered before a quiet second')
  assert.equal((await held).status, 200)
})

test('a client that goes away while held is not held any more', async () => {
  const target = await startTarget()
  const proxy = await startProxy(target.port, '/api/v1/commands', 500)
  const goneAt = Date.now()
  await postAndGoAway(proxy, '/api/v1/commands', 100)
  const reply = await get(proxy, '/proxy/idle')
  assert.equal(reply.status, 200)
  assert.ok(Date.now() - goneAt < 5000)
  await sleep(600)
  assert.deepEqual(target.received, [], 'a request whose client was gone reached the target')
})

test('a request already on its way to the target keeps the proxy busy until the target has answered', async () => {
  // The target takes longer than the quiet second, so only the open request can keep idle waiting.
  const target = await startTarget(1300)
  const proxy = await startProxy(target.port, '/api/v1/commands', 200)
  const out = http.request({ host: '127.0.0.1', port: proxy, method: 'POST', path: '/api/v1/commands' })
  out.on('error', () => {})
  out.end('{}')
  // The forward has started once the target has the request, however slow the machine is.
  while (target.received.length === 0) await sleep(10)
  out.destroy()
  const reply = await get(proxy, '/proxy/idle')
  assert.equal(reply.status, 200)
  assert.equal(target.answered.length, 1, 'idle answered before the target had')
})

// A client that writes its whole request and goes away at once: the proxy may see the request end after the socket
// closed. Such a command must not reach the target, and idle may answer.
for (const hold of [0, 300]) {
  test(`a request whose client went away right after its body is never passed on (hold ${hold} ms)`, async () => {
    const target = await startTarget()
    const proxy = await startProxy(target.port, '/api/v1/commands', hold)
    for (let attempt = 0; attempt < 20; attempt += 1) {
      const out = http.request({ host: '127.0.0.1', port: proxy, method: 'POST', path: '/api/v1/commands' })
      out.on('error', () => {})
      out.end('{}')
      out.on('socket', socket => socket.once('connect', () => setImmediate(() => out.destroy())))
    }
    assert.equal((await get(proxy, '/proxy/idle')).status, 200)
    await sleep(hold + 300)
    assert.deepEqual(target.received, [], 'a request whose client was gone reached the target')
  })
}

test('a request line that does not read gets 400, and the proxy keeps serving', async () => {
  const target = await startTarget()
  const proxy = await startProxy(target.port, '/api/v1/commands', 0)
  const text = await rawExchange(proxy, 'GET http://[ HTTP/1.1\r\nHost: x\r\n\r\n')
  assert.match(text, /^HTTP\/1\.1 400/)
  const reply = await get(proxy, '/proxy/count?path=/x')
  assert.equal(reply.status, 200)
  assert.equal(reply.text, '0')
})

test('a request line the parser refuses gets 400, and the proxy keeps serving', async () => {
  const target = await startTarget()
  const proxy = await startProxy(target.port, '/api/v1/commands', 0)
  const text = await rawExchange(proxy, 'NOT A REQUEST\r\n\r\n')
  assert.match(text, /^HTTP\/1\.1 400/)
  assert.equal((await get(proxy, '/proxy/count?path=/x')).status, 200)
})
