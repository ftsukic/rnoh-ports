import { Redirect } from 'expo-router'
import { isKeyboardProbeMode } from '@/features/keyboard/keyboard-probe-mode'
import KeyboardSyncPoc from '@/features/keyboard/keyboard-sync-poc'

export default function KeyboardSyncRoute() {
  const mode = process.env.EXPO_PUBLIC_RNOH_KEYBOARD_PROBE
  if (!isKeyboardProbeMode(mode))
    return <Redirect href="/" />

  return <KeyboardSyncPoc mode={mode} />
}
