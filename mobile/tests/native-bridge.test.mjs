import test from 'node:test'
import assert from 'node:assert/strict'
import { makeApiFetch, makeLocationService } from '../src/native-bridge.js'
const baseUrl = 'https://example.com'
const granted = { checkPermissions: async () => ({ location: 'granted', coarseLocation: 'granted' }) }
const tick = () => new Promise(resolve => setImmediate(resolve))
test('web preserves relative API path and options', async () => {
  const opts = { method: 'POST' }
  const api = makeApiFetch({ native: false, browserFetch: (...args) => args })
  assert.deepEqual(await api('/api/route', opts), ['/api/route', opts])
})
test('native GET search forwards query, POST route forwards JSON, preserves status', async () => {
  const calls = []
  const api = makeApiFetch({ native: true, baseUrl, http: { request: async o => { calls.push(o); return { status: 200, data: { routes: [] } } } } })
  const result = await api('/api/search?q=Golden+Gate&lat=37')
  assert.deepEqual(await result.json(), { routes: [] })
  assert.equal(calls[0].url, `${baseUrl}/api/search?q=Golden+Gate&lat=37`)
  const body = { start: { lat: 37 }, preferences: { hills: 0.5 } }
  await api('/api/route', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
  assert.equal(calls[1].method, 'POST')
  assert.deepEqual(calls[1].data, body)
})
test('native failure and abort behave like fetch for callers', async () => {
  const api = makeApiFetch({ native: true, baseUrl, http: { request: async () => ({ status: 500, data: '{"error":"failed"}' }) } })
  const r = await api('/api/route'); assert.equal(r.ok, false); assert.deepEqual(await r.json(), { error: 'failed' })
  const pending = makeApiFetch({ native: true, baseUrl, http: { request: () => new Promise(() => {}) } })
  const controller = new AbortController(); const promise = pending('/api/search', { signal: controller.signal }); controller.abort()
  await assert.rejects(promise, { name: 'AbortError' })
})
test('GPS watch forwards coordinates and clears plugin watch', async () => {
  let callback; const cleared = []; const received = []
  const location = makeLocationService({ native: true, geolocation: { ...granted, watchPosition: async (o,c) => { callback = c; return 'gps-1' }, clearWatch: async o => cleared.push(o.id) } })
  const id = location.watchPosition(p => received.push(p), assert.fail, {})
  await tick(); callback({ coords: { latitude: 37, longitude: -122 } }); location.clearWatch(id); callback({ coords: {} }); await tick()
  assert.equal(received.length, 1); assert.deepEqual(cleared, ['gps-1'])
})
test('GPS cleanup while watch is pending and permission errors', async () => {
  let complete; const cleared = []
  const location = makeLocationService({ native: true, geolocation: { ...granted, watchPosition: () => new Promise(r => complete = r), clearWatch: async o => cleared.push(o.id) } })
  const id = location.watchPosition(assert.fail, assert.fail, {}); await tick(); location.clearWatch(id); complete('late'); await tick(); assert.deepEqual(cleared, ['late'])
  const denied = makeLocationService({ native: true, geolocation: { ...granted, watchPosition: async () => { throw { code: 'OS-PLUG-GLOC-0003' } } } })
  const err = await new Promise(r => denied.watchPosition(assert.fail, r, {})); assert.equal(err.code, 1)
})

test('first launch requests native permission before starting GPS', async () => {
  const calls = []
  const service = makeLocationService({ native: true, geolocation: {
    checkPermissions: async () => { calls.push('check'); return { location: 'prompt' } },
    requestPermissions: async options => { calls.push('request'); assert.deepEqual(options.permissions, ['location']); return { location: 'granted' } },
    watchPosition: async () => { calls.push('watch'); return 'gps' },
  } })
  service.watchPosition(assert.fail, assert.fail, {})
  await tick()
  assert.deepEqual(calls, ['check', 'request', 'watch'])
})
test('denied permission does not start GPS or prompt again', async () => {
  const service = makeLocationService({ native: true, geolocation: {
    checkPermissions: async () => ({ location: 'denied', coarseLocation: 'denied' }),
    requestPermissions: assert.fail, watchPosition: assert.fail,
  } })
  const error = await new Promise(resolve => service.watchPosition(assert.fail, resolve, {}))
  assert.equal(error.code, 1)
})
test('denial from the first permission prompt is handled', async () => {
  const service = makeLocationService({ native: true, geolocation: {
    checkPermissions: async () => ({ location: 'prompt' }),
    requestPermissions: async () => ({ location: 'denied' }), watchPosition: assert.fail,
  } })
  const error = await new Promise(resolve => service.watchPosition(assert.fail, resolve, {}))
  assert.equal(error.code, 1)
})
test('remount during native permission prompt shares the same request', async () => {
  let finish; let requests = 0; let watches = 0
  const service = makeLocationService({ native: true, geolocation: {
    checkPermissions: async () => ({ location: 'prompt' }),
    requestPermissions: () => { requests++; return new Promise(resolve => { finish = resolve }) },
    watchPosition: async () => { watches++; return 'gps' },
  } })
  const first = service.watchPosition(assert.fail, assert.fail, {})
  await tick(); service.clearWatch(first)
  service.watchPosition(assert.fail, assert.fail, {})
  await tick(); finish({ location: 'granted' }); await tick()
  assert.equal(requests, 1); assert.equal(watches, 1)
})
test('browser location interface is unchanged', () => {
  const browserLocation = { watchPosition() {} }
  assert.equal(makeLocationService({ native: false, browserLocation }), browserLocation)
})
