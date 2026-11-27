import { Redirect } from 'expo-router'
import { isKeyboardProbeMode } from '@/features/keyboard/keyboard-probe-mode'
import BottomInputScreen from '@/features/messages/screens/bottom-input-screen'

export default function IndexRoute() {
  const mode = process.env.EXPO_PUBLIC_RNOH_KEYBOARD_PROBE
  if (isKeyboardProbeMode(mode))
    return <Redirect href="./keyboard-sync-poc" />

  return <BottomInputScreen />
}
