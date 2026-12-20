import { Capacitor, CapacitorHttp } from '@capacitor/core'
import { Geolocation } from '@capacitor/geolocation'
import { makeApiFetch, makeLocationService } from './native-bridge.js'

export const isNativeApp = Capacitor.isNativePlatform()
const native = isNativeApp
const baseUrl = import.meta.env.VITE_API_BASE_URL || 'https://comfort-walk-660334853781.us-west1.run.app'
export const apiFetch = makeApiFetch({ native, http: CapacitorHttp, baseUrl, browserFetch: (...args) => fetch(...args) })
export const locationService = makeLocationService({ native, geolocation: Geolocation, browserLocation: navigator.geolocation })
