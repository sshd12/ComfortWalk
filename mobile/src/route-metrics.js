// The UI displays the maneuver AFTER this index. Advance only at the turn.
export function maneuverIndexAt(maneuvers, progressMeters) {
  let index = 0
  while (index + 1 < maneuvers.length &&
    maneuvers[index + 1].cumulativeDistanceMeters <= progressMeters) index++
  return index
}

export function canopyPercent(route) {
  const value = route.treeCoverPercent
  if (route.canopyDataAvailable === false || value == null || value === '') return null
  const percent = Number(value)
  return Number.isFinite(percent) ? percent : null
}

export function canopyComparison(route, baseline) {
  const current = canopyPercent(route)
  const base = canopyPercent(baseline)
  if (current === null || base === null) return 'no tree data here'
  const delta = current - base
  if (Math.abs(delta) < 0.05) return 'same tree cover'
  const points = Number(Math.abs(delta).toFixed(1))
  return `${delta > 0 ? '+' : '−'}${points} percentage ${points === 1 ? 'point' : 'points'} of tree cover`
}

export function avoidsSteepGrade(route, baseline) {
  const limit = Number(route.steepThresholdPercent) || 10
  return baseline.maximumGradePercent >= limit &&
    route.maximumGradePercent != null && route.maximumGradePercent < limit
}

// Use the real extrema for labels, even when the plot needs a minimum scale.
export function elevationScale(elevations) {
  const min = Math.min(...elevations)
  const max = Math.max(...elevations)
  const range = Math.max(5, max - min)
  const bottom = min - (range - (max - min)) / 2
  return { min, max, fraction: value => (value - bottom) / range }
}
