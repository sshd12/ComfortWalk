// Convert geometry distances to the router's distance scale before comparing turns.
export function routeMeters(hit, route) {
  return hit.totalDistanceMeters > 0 && route.distanceMeters > 0
    ? hit.progressMeters * route.distanceMeters / hit.totalDistanceMeters
    : hit.progressMeters
}

export function makeGuidance(route, project) {
  const events = (route.maneuvers || [])
    .filter(m => m.cumulativeDistanceMeters > 0 && /left|right/i.test(m.modifier))
    .map(m => ({ at: m.cumulativeDistanceMeters, title: m.instruction, crossing: false }))
  for (const { lon, lat } of route.crosswalks || []) {
    const hit = project({ longitude: lon, latitude: lat }, route.coordinates)
    if (!hit || hit.distanceToRouteMeters > 15) continue
    const at = routeMeters(hit, route)
    const nearby = events.find(e => Math.abs(e.at - at) <= 10)
    if (nearby) nearby.crossing = true
    else events.push({ at, title: 'Crossing ahead', crossing: true })
  }
  events.sort((a, b) => a.at - b.at)
  const sent = new Set()
  return (hit, fix, now = Date.now()) => {
    if (!fix || !(fix.coords.accuracy <= 25) || !(Math.abs(now - fix.timestamp) < 15000)
      || hit.distanceToRouteMeters > 40) return null
    const meters = routeMeters(hit, route)
    const event = events.find(e => e.at >= meters && e.at <= meters + 25)
    if (!event) return null
    const alert = !sent.has(event)
    sent.add(event)
    return { ...event, alert }
  }
}
