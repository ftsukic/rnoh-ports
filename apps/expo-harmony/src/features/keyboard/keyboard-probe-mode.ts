const keyboardProbeModes = ['resize', 'offset', 'none', 'animator', 'native', 'kbc'] as const

export type KeyboardProbeMode = typeof keyboardProbeModes[number]

export function isKeyboardProbeMode(mode: string | undefined): mode is KeyboardProbeMode {
  return keyboardProbeModes.some(candidate => candidate === mode)
}
