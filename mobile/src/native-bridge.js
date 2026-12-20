// Dependency-injected bridge: the browser keeps its existing behavior.
export function makeApiFetch({ native, http, baseUrl, browserFetch }) {
  return async function apiFetch(path, options = {}) {
    if (!native) return browserFetch(path, options)
    const url = new URL(path, baseUrl)
    if (url.protocol !== 'https:') throw new Error('The mobile routing server must use HTTPS.')
    const signal = options.signal
    if (signal?.aborted) throw new DOMException('Aborted', 'AbortError')
    let onAbort
    const request = http.request({
      url: url.href,
      method: options.method || 'GET',
      headers: { Accept: 'application/json', ...options.headers },
      ...(options.body == null ? {} : { data: JSON.parse(options.body) }),
      connectTimeout: 15000,
      readTimeout: 120000,
    })
    try {
      const result = signal ? await Promise.race([
        request,
        new Promise((_, reject) => {
          onAbort = () => reject(new DOMException('Aborted', 'AbortError'))
          signal.addEventListener('abort', onAbort, { once: true })
          if (signal.aborted) onAbort()
        }),
      ]) : await request
      return {
        ok: result.status >= 200 && result.status < 300,
        status: result.status,
        json: async () => typeof result.data === 'string' ? JSON.parse(result.data) : result.data,
      }
    } finally {
      if (onAbort) signal.removeEventListener('abort', onAbort)
    }
  }
}

function normalizeLocationError(error) {
  const code = error?.code
  return {
    code: code === 1 || ['OS-PLUG-GLOC-0003', 'OS-PLUG-GLOC-0008'].includes(code) ? 1
      : code === 3 || code === 'OS-PLUG-GLOC-0010' ? 3 : 2,
    message: error?.message || 'Unable to access location.',
  }
}

export function makeLocationService({ native, geolocation, browserLocation }) {
  if (!native) return browserLocation
  const watches = new Map()
  let nextId = 0
  let permissionRequest = null
  function ensurePermission() {
    if (!permissionRequest) {
      permissionRequest = (async () => {
        let status = await geolocation.checkPermissions()
        if (status.location === 'prompt' || status.location === 'prompt-with-rationale') {
          status = await geolocation.requestPermissions({ permissions: ['location'] })
        }
        if (status.location !== 'granted' && status.coarseLocation !== 'granted') {
          throw { code: 1, message: 'Location permission was denied.' }
        }
      })().finally(() => { permissionRequest = null })
    }
    return permissionRequest
  }
  return {
    watchPosition(success, failure, options) {
      const id = ++nextId
      const watch = { pluginId: null, cancelled: false }
      watches.set(id, watch)
      const report = error => { if (!watch.cancelled) failure?.(normalizeLocationError(error)) }
      Promise.resolve().then(async () => {
        if (watch.cancelled) return
        await ensurePermission()
        if (watch.cancelled) return
        watch.pluginId = await geolocation.watchPosition(options, (position, error) => {
          if (watch.cancelled) return
          if (error) report(error)
          else if (position) success(position)
        })
        if (watch.cancelled) await geolocation.clearWatch({ id: watch.pluginId })
      }).catch(error => {
        report(error)
        watches.delete(id)
      })
      return id
    },
    clearWatch(id) {
      const watch = watches.get(id)
      if (!watch) return
      watches.delete(id)
      watch.cancelled = true
      if (watch.pluginId !== null) {
        Promise.resolve(geolocation.clearWatch({ id: watch.pluginId })).catch(console.warn)
      }
    },
  }
}
