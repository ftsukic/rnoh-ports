import tseslint from 'typescript-eslint'

export default [
  {
    files: [
      'apps/expo-harmony/{app,src}/**/*.{ts,tsx}',
      'packages/rnoh-keyboard-insets/src/**/*.{ts,tsx}',
    ],
    languageOptions: { parser: tseslint.parser },
    plugins: { '@typescript-eslint': tseslint.plugin },
    rules: {
      'no-debugger': 'error',
      '@typescript-eslint/no-unused-vars': ['error', { argsIgnorePattern: '^_' }],
    },
  },
]
