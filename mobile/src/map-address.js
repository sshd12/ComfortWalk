// The closest feature may be a street, landmark or building.
export function mapAddress(feature) {
  const p = feature?.properties
  if (!p) return ''
  const street = p.street || (p.type === 'street' ? p.name : '')
  const line = street && p.housenumber
    ? `${p.housenumber} ${street}`
    : p.name || street
  const city = p.city || p.locality
  return [...new Set([line, city].filter(Boolean))].join(', ')
}

export async function lookupMapAddress({ latitude, longitude }, signal) {
  const query = new URLSearchParams({
    lat: latitude, lon: longitude, limit: 1, lang: 'en'
  })
  const result = await fetch(`https://photon.komoot.io/reverse?${query}`, { signal })
  if (!result.ok) return ''
  return mapAddress((await result.json()).features?.[0])
}
