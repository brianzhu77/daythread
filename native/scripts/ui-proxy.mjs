// The proxy in front of two of the UI tests' seeded servers (see ui-test.sh):
//   node ui-proxy.mjs <listen port> <target port> <held path> <milliseconds>
// (listen port 0: the system chooses; the first line on stdout is `listening <port>`).
// It listens on 127.0.0.1 and passes everything on to 127.0.0.1:<target port>, a POST whose path starts with <held path>
// that many milliseconds late (0: at once), and counts each POST by its path.
//   GET /proxy/count?path=<path>  answers that count as text.
//   GET /proxy/idle               answers 200 `idle` once no request on the held path is open and none was received in
//                                 the last second (counted from a request's arrival, not its answer); 503 after 60
//                                 seconds of waiting.
// Both are answered here and never passed on.
import http from 'node:http'
import { pathToFileURL } from 'node:url'

const QUIET_MS = 1000
const IDLE_GIVE_UP_MS = 60_000
const POLL_MS = 25

// The proxy as a server that is not listening yet; the tests drive its handler directly.
export function createProxy(target, held, late) {
  const counts = new Map()
  // Requests on the held path that were received and have been neither answered nor dropped.
  let open = 0
  let lastReceivedAt = Number.NEGATIVE_INFINITY

  const isIdle = () => open === 0 && Date.now() - lastReceivedAt >= QUIET_MS

  function answerWhenIdle(reply) {
    const giveUpAt = Date.now() + IDLE_GIVE_UP_MS
    const check = () => {
      if (reply.destroyed) return
      if (isIdle()) {
        reply.writeHead(200, { 'content-type': 'text/plain' })
        reply.end('idle')
      } else if (Date.now() >= giveUpAt) {
        reply.writeHead(503, { 'content-type': 'text/plain' })
        reply.end('busy')
      } else {
        setTimeout(check, POLL_MS)
      }
    }
    check()
  }

  function badRequest(reply) {
    reply.writeHead(400, { 'content-type': 'text/plain', connection: 'close' })
    reply.end('bad request')
  }

  const server = http.createServer((request, reply) => {
    let url
    try {
      url = new URL(request.url, 'http://127.0.0.1')
    } catch {
      badRequest(reply)
      return
    }
    if (request.method === 'GET' && url.pathname === '/proxy/count') {
      reply.writeHead(200, { 'content-type': 'text/plain' })
      reply.end(String(counts.get(url.searchParams.get('path')) ?? 0))
      return
    }
    if (request.method === 'GET' && url.pathname === '/proxy/idle') {
      answerWhenIdle(reply)
      return
    }

    const onHeldPath = url.pathname.startsWith(held)
    let closed = false
    const close = () => {
      if (closed) return
      closed = true
      if (onHeldPath) open -= 1
    }
    if (onHeldPath) {
      open += 1
      lastReceivedAt = Date.now()
    }

    // `forwarding` is set once the request is on its way: from then on the client going away does not close it, so the
    // proxy is not idle while a command may still reach the server. Before that (waiting for its body, or held) it is
    // dropped and never passed on.
    let forwarding = false
    let holdTimer
    reply.on('close', () => {
      if (forwarding) return
      clearTimeout(holdTimer)
      close()
    })

    const chunks = []
    request.on('data', chunk => chunks.push(chunk))
    request.on('end', () => {
      if (request.method === 'POST') counts.set(url.pathname, (counts.get(url.pathname) ?? 0) + 1)
      // The client may have gone before its request ended: then nothing is open or timed, and nothing may be passed on.
      if (onHeldPath && closed) return
      const forward = () => {
        forwarding = true
        const out = http.request(
          { host: '127.0.0.1', port: target, path: request.url, method: request.method, headers: request.headers },
          answer => {
            if (!reply.destroyed) reply.writeHead(answer.statusCode, answer.headers)
            answer.on('data', chunk => {
              if (!reply.destroyed) reply.write(chunk)
            })
            answer.on('end', () => {
              if (!reply.destroyed) reply.end()
              close()
            })
            answer.on('error', close)
          },
        )
        out.on('error', () => {
          if (!reply.destroyed && !reply.headersSent) {
            reply.writeHead(502)
            reply.end()
          }
          close()
        })
        out.end(Buffer.concat(chunks))
      }
      if (request.method === 'POST' && late > 0 && onHeldPath) holdTimer = setTimeout(forward, late)
      else forward()
    })
  })

  server.on('clientError', (_error, socket) => {
    if (socket.writable) socket.end('HTTP/1.1 400 Bad Request\r\nconnection: close\r\n\r\n')
    else socket.destroy()
  })
  return server
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [port, target, held, late] = [
    Number(process.argv[2]),
    Number(process.argv[3]),
    process.argv[4],
    Number(process.argv[5]),
  ]
  const server = createProxy(target, held, late)
  // Port 0 lets the system choose; the line says which, for a caller that cannot know it.
  server.listen(port, '127.0.0.1', () => console.log(`listening ${server.address().port}`))
}
