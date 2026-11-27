# Expo Harmony 示例

这个示例使用 Expo CNG 生成 Harmony 原生工程，并通过 pnpm workspace 引用 [`@ftsukic/rnoh-keyboard-insets`](../../packages/rnoh-keyboard-insets/README.md)。页面参考 Altron `apps/harmony` 聊天页的消息区与底部输入区布局，用底部聊天输入框体验键盘避让，并提供表情、快捷短语两个可切换面板。

## 目录结构

路由放在项目根目录的 `app/`，页面实现放在 `src/features/messages/screens/`；消息组件、键盘状态和动画 hook 按功能归在 `src/features/messages/` 下。这个划分沿用 `expo-harmony/apps/demo` 的 `app/` 路由与 `src/` 业务代码分层。

## 版本与验收状态

示例沿用 Altron 的工具链：Expo SDK 57.0.31、React Native 0.86.3、RNOH 0.86.1。workspace 键盘 HAR 依赖同一版本的 RNOH。工程最低兼容版本设为 HarmonyOS 5.0.5（API 17），target SDK 为 26.0.0；API 17 模拟器已运行键盘探针，真机运行和逐帧同步仍待验收。

页面使用 `KeyboardInsetsView` 手动模式，以原生键盘位置驱动底部输入区。Composer 按 Altron 的 `closed / keyboard / panel` 状态切换；表情和快捷短语面板绝对定位在底部，与键盘共用空间，不改变消息区的布局。生成的 RNOH 宿主需使用 `KeyboardAvoidMode.NONE`，避免系统窗口避让与组件重复移动；本包不会改写窗口级键盘模式，具体行为见[包说明](../../packages/rnoh-keyboard-insets/README.md#harmony-工程接入)。

| 项目 | 版本/状态 |
| --- | --- |
| Expo SDK | 57.0.31 |
| React Native | 0.86.3 |
| Expo Harmony / RNOH | 57.0.31-harmony.1 / 0.86.1 |
| `@ftsukic/rnoh-keyboard-insets` | workspace 包 1.0.0；HAR 声明 RNOH 0.86.1 |
| HarmonyOS 兼容 / target | 5.0.5（API 17） / 26.0.0 |
| HarmonyOS 构建与运行 | 见[测量报告](../../docs/keyboard-sync-validation.md) |

## 启动

在仓库根目录安装 workspace 依赖后，先运行 Harmony 环境诊断：

```sh
pnpm install
pnpm --filter expo-harmony-example doctor:harmony
```

生成 Harmony 原生工程并启动：

```sh
pnpm --filter expo-harmony-example prebuild:harmony
pnpm --filter expo-harmony-example run:harmony
```

`harmony/` 是 CNG 生成目录，已加入忽略规则。Metro 使用 8037 端口；如需单独启动：

```sh
pnpm --filter expo-harmony-example start:harmony
```

签名配置可通过 `EXPO_HARMONY_SIGNING_CONFIG_FILE` 指向仓库外的本地 JSON 文件。不要把签名材料提交到仓库。

### 从 workspace HAR 构建 HAP

Windows 上重建键盘 HAR 后，使用以下命令刷新生成工程的 OHPM 解包缓存，再 clean 并构建 HAP。这样 CMake autolinking 会编译 workspace HAR 中的当前 C++ 源码，而不是复用旧 HAR 的解包内容。

```powershell
$env:DEVECO_SDK_HOME = 'D:\dev\DevEco Studio\sdk'
pnpm --filter expo-harmony-example build:harmony-hap
```

`DEVECO_SDK_HOME` 应指向本机 DevEco SDK。脚本会核对 HAP 内 arm64-v8a 与 x86_64 键盘库均包含 ArkUI Native Animator 标记，并输出 HAP SHA-256。

## 键盘测量

将 `EXPO_PUBLIC_RNOH_KEYBOARD_PROBE` 设为 `kbc` 可在 API 17 上复现 KBC 的补间方式。CNG 使用 `NONE`，高度回调触发避让区查询，C++ 按 VSync 时间戳补间 150 ms，Composer 通过 Worklet 应用位置。原生日志用 `kbcEndpoint`、`cppKbcStart` 和 `cppKbcFinish` 标记这一轮过渡。判断与系统键盘的相位差仍需要同屏录像。

通过环境变量选择探针构建。为每个候选方案单独预生成、构建和安装。使用 debug Metro 时，启动 Metro 的终端也需要设置相同值。

```powershell
$env:EXPO_PUBLIC_RNOH_KEYBOARD_PROBE = 'none' # 或 resize、offset、animator、native
$env:EXPO_PUBLIC_RNOH_KEYBOARD_PROBE_SOURCE = 'height' # 或 area
pnpm --filter expo-harmony-example prebuild:harmony --no-clean --no-install
pnpm --filter expo-harmony-example run:harmony --device <HDC目标>
```

探针会自动打开。animator 使用 NONE 窗口模式和键盘库现有的 ArkTS Animator，Composer 由 Worklet 应用位置；native 在 API 20+ 使用 Will 事件提供的系统曲线配置，由 C++ ArkUI Native Animator 直接更新 `KeyboardInsetsView` 的原生位移，同时发出 Fabric 位置事件供 Worklet 观测。API 17 没有 Will 动画配置事件，因此不会启动这条路径。聚焦输入框显示键盘，收起后点击 **Export samples** 将 Worklet 和 RN 布局样本写入日志。点击 **Block JS (2.5 s)** 后立即用系统返回键收键盘，用于检查原生帧和 UI Runtime 事件能否在 RN JS 忙时继续工作。用 `hdc -t <HDC目标> shell hilog -x -e RnohKeyboardProbe` 读取 ArkTS 和 C++ 样本；`cppNativeStart/cppNativeFinish` 表示原生 Animator 生命周期，旧逐帧路径的 `cppAutoApply` 不能代表新路径。调试构建的 JS 输出也可从 Metro 日志采集。报告中用录像单独测量键盘顶部和粉色 Composer 底边。

要恢复聊天示例，移除这两个环境变量后，重新预生成并构建。API 12 的 [ArkUI 探针](../harmony-api12-keyboard-probe/) 单独构建。
