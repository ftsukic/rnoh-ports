# HarmonyOS API 12 键盘探针

该 ArkUI HAP 使用 API 12 兼容配置，编译目标为 26.0.0。默认使用 RESIZE 让原生布局随系统键盘调整。键盘收起时可点击 Switch to OFFSET，将相同输入框切至系统页面上抬模式进行对照。探针用单调时钟记录键盘高度、键盘避让区和根布局尺寸，供固定键盘的逐帧录像对照。

在当前目录用 DevEco Studio 26 打开工程，或在 PowerShell 构建。

```powershell
$env:DEVECO_SDK_HOME = 'D:/dev/DevEco Studio/sdk'
& 'D:/dev/DevEco Studio/tools/hvigor/bin/hvigorw.bat' --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
```

HAP 位于 `entry/build/default/outputs/default/`。安装到目标设备后，打开应用，聚焦并收起输入框，使用 `hdc -t <目标> shell hilog -x -e RnohKeyboardProbe` 导出记录。API 12 运行结果应来自 API 12 设备。
