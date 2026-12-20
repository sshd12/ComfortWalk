import { Capacitor, SystemBars, SystemBarsStyle, SystemBarType } from '@capacitor/core'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'

import {
  setWorkerUrl
} from 'maplibre-gl'

import workerUrl
  from 'maplibre-gl/dist/maplibre-gl-worker.mjs?worker&url'

import './index.css'

import App from './App.jsx'

setWorkerUrl(
  workerUrl
)

if (Capacitor.getPlatform() === 'ios') {
  SystemBars.setStyle({ bar: SystemBarType.StatusBar, style: SystemBarsStyle.Light })
    .catch(error => console.warn('Unable to adjust system bars', error))
}

createRoot(
  document.getElementById('root')
).render(
  <StrictMode>
    <App />
  </StrictMode>
)