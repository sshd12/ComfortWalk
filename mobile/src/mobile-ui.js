// WKWebView closes its software keyboard when the focused input resigns focus.
export function dismissSearchKeyboard(doc = globalThis.document) {
  const field = doc?.activeElement
  if (field?.matches?.('.search-wrapper input')) {
    field.blur()
    return true
  }
  return false
}

// Height follows the finger, with hard bounds at the two end stops.
export function draggedSheetHeight(startHeight, startY, y, min, max) {
  return Math.min(max, Math.max(min, startHeight + startY - y))
}

// Project a short flick, then settle at the nearest of three detents.
export function nearestSheetDetent(height, velocity, stops) {
  const projected = height + Math.max(-220, Math.min(220, velocity * 180))
  return Object.entries(stops).reduce((best, next) =>
    Math.abs(next[1] - projected) < Math.abs(best[1] - projected) ? next : best
  )[0]
}

const INTRO_STORAGE_KEY = 'comfortwalk.introSeen.v1'
export function readIntroSeen(storage) {
  try { return (storage ?? globalThis.localStorage)?.getItem(INTRO_STORAGE_KEY) === '1' } catch { return false }
}
export function writeIntroSeen(storage) {
  try { (storage ?? globalThis.localStorage)?.setItem(INTRO_STORAGE_KEY, '1') } catch { /* storage unavailable */ }
}
