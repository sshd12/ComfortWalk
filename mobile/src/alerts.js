import { LocalNotifications } from '@capacitor/local-notifications'
import { Haptics } from '@capacitor/haptics'
import { isNativeApp } from './native.js'

const id = 101
let enabled = false
let generation = 0
let timer

export async function beginAlerts() {
  if (!isNativeApp) return
  const walk = ++generation
  enabled = false
  try {
    let status = await LocalNotifications.checkPermissions()
    if (status.display.startsWith('prompt')) status = await LocalNotifications.requestPermissions()
    if (status.display !== 'granted') return
    await LocalNotifications.createChannel({
      id: 'directions', name: 'Walking directions', importance: 4, vibration: true
    })
    if (walk === generation) enabled = true
  } catch (error) { console.warn('Notification setup failed', error) }
}

export function clearAlert() {
  clearTimeout(timer)
  if (isNativeApp) LocalNotifications.removeDeliveredNotificationsById({ ids: [id] }).catch(console.warn)
}

export function endAlerts() {
  generation++
  enabled = false
  clearAlert()
}

export async function showAlert(cue) {
  if (!isNativeApp || !cue?.alert) return
  if (enabled) {
    try {
      await LocalNotifications.schedule({ notifications: [{
        id, title: cue.title, channelId: 'directions', smallIcon: 'ic_direction',
        body: cue.crossing ? 'Crossing ahead. Check traffic and signals.' : 'Turn coming up within 25 m.'
      }] })
      clearTimeout(timer)
      timer = setTimeout(clearAlert, 20000)
      return
    } catch (error) { console.warn('Unable to notify', error) }
  }
  Haptics.vibrate({ duration: 200 }).catch(console.warn)
}
