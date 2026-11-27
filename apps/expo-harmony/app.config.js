'use strict'

const { env } = require('node:process')
const {
  withHvigorConfig,
  withIndexPage,
  withRootOhPackage,
} = require('@expo-harmony/config-plugins')

module.exports = ({ config }) => {
  const signingConfigFile = env.EXPO_HARMONY_SIGNING_CONFIG_FILE
  const probeMode = env.EXPO_PUBLIC_RNOH_KEYBOARD_PROBE
  if (probeMode && !['resize', 'offset', 'none', 'animator', 'native', 'kbc'].includes(probeMode))
    throw new Error('EXPO_PUBLIC_RNOH_KEYBOARD_PROBE must be resize, offset, none, animator, native, or kbc.')

  const observeWindowOnly = probeMode && ['resize', 'offset', 'none', 'kbc'].includes(probeMode)
  const probeSource = env.EXPO_PUBLIC_RNOH_KEYBOARD_PROBE_SOURCE || 'height'
  if (observeWindowOnly && probeSource !== 'height' && probeSource !== 'area')
    throw new Error('EXPO_PUBLIC_RNOH_KEYBOARD_PROBE_SOURCE must be height or area.')

  const avoidMode = probeMode === 'resize' || probeMode === 'offset' ? probeMode.toUpperCase() : 'NONE'

  const expoConfig = {
    ...config,
    ...(probeMode ? { orientation: 'default' } : {}),
    harmony: {
      ...config.harmony,
      ...(signingConfigFile ? { signingConfigFile } : {}),
    },
  }

  const withApi26OhPackage = withRootOhPackage(expoConfig, (mod) => {
    mod.modResults = { ...mod.modResults, modelVersion: '6.0.0' }
    return mod
  })
  const withApi26HvigorConfig = withHvigorConfig(withApi26OhPackage, (mod) => {
    mod.modResults = { ...mod.modResults, modelVersion: '6.0.0' }
    return mod
  })

  return withIndexPage(withApi26HvigorConfig, (mod) => {
    const setup = `  aboutToAppear(): void {
${probeMode ? `    AppStorage.setOrCreate('RnohKeyboardDiagnosticSource', '${probeSource}');
    AppStorage.setOrCreate('RnohKeyboardRawOnly', ${observeWindowOnly});
    AppStorage.setOrCreate('RnohKeyboardKbcProbe', ${probeMode === 'kbc'});
` : ''}    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.${avoidMode});
  }

`
    const marker = '  build(): void {'
    if (!mod.modResults.includes(marker))
      throw new Error('Could not find the Expo Harmony Index page insertion point.')

    const keyboardAvoidModeImport = "import { KeyboardAvoidMode } from '@ohos.arkui.UIContext';"
    mod.modResults = `${keyboardAvoidModeImport}\n${mod.modResults.replace(marker, `${setup}${marker}`)}`
    return mod
  })
}
