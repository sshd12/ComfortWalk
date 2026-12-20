// Count each sustained rise from valley to peak. A drop of at most a meter
// is treated as noise, not the start of a second climb.
export function calculateTotalAscent(samples) {
  const noise = 1
  let valley = Infinity
  let peak = -Infinity
  let ascent = 0
  for (const sample of samples ?? []) {
    const height = Number.isFinite(sample.rawElevation)
      ? sample.rawElevation : sample.elevation
    if (!Number.isFinite(height)) continue
    if (peak - height > noise) {
      if (peak - valley > noise) ascent += peak - valley
      valley = peak = height
    } else {
      valley = Math.min(valley, height)
      peak = Math.max(peak, height)
    }
  }
  return ascent + (peak - valley > noise ? peak - valley : 0)
}
