'use strict'

const { env } = require('node:process')
const { withHarmonyConfig } = require('@expo-harmony/metro-config')
const { getDefaultConfig } = require('expo/metro-config')

const projectRoot = __dirname
const isHarmony = env.EXPO_METRO_TARGET === 'harmony'
const config = getDefaultConfig(projectRoot)

module.exports = withHarmonyConfig(config, {
  enabled: isHarmony,
  projectRoot,
})
