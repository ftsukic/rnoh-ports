import { Stack } from 'expo-router'

export default function RootLayout() {
  return (
    <Stack>
      <Stack.Screen
        name="index"
        options={{
          title: '底部输入框',
          headerBackVisible: false,
        }}
      />
    </Stack>
  )
}
