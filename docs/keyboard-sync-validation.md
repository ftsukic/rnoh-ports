# Harmony 键盘同步测量

## 决策

聊天页集成暂停，等待 60 Hz 和 120 Hz 真机的逐帧录像。模拟器数据表明现有窗口回调只提供端点，系统 `RESIZE` 在稳定态能把 RN 布局收敛到键盘上方，但尚未证明动画过程同步。比较使用系统 `RESIZE` 和单一窗口位置事件驱动。当前聊天实现继续使用已有的避让路径。该路径在 API 20+ 会使用 Will 事件的配置启动 ArkUI Animator，在 Animator 生效期间跳过窗口高度／避让区回调。因此它只能作为曲线近似对照。

测量构建读取真实窗口回调。ArkTS 同时记录两路原始 px 值和生命周期事件，仅将选中的高度来源送给 C++。C++ 记录接收与 Fabric 发出时的序号、tag、单调时钟和 dp 值。已有 `useEvent` 监听在 Worklet 内记录位置，再测量 RN 根视图和粉色 Composer 底边。Worklet 以本地单调时钟用于间隔分析，附带墙钟毫秒用于与 hilog 粗对齐。画面的相位差应从同一段录像的键盘顶边与 Composer 底边计算。

两个 `NONE` 来源由构建环境变量切换。`RESIZE` 构建仍记录同样的事件，Composer 的位置由系统改变根布局。测试入口和采样步骤见 [Expo Harmony 示例](../apps/expo-harmony/README.md) 和 [API 12 探针](../apps/harmony-api12-keyboard-probe/README.md)。

## API 与当前证据

| API | 能力及本仓库覆盖 |
| --- | --- |
| 12 | 独立 ArkUI 探针的兼容版本。高度事件、避让区与 `RESIZE` 可用。已构建 HAP，API 12 设备运行待验证。 |
| 17 | Expo 示例最低版本。当前正确生成的 `RESIZE` HAP 已安装启动；新鲜样本确认稳定态几何值，动画相位仍需录像验收。API 12 探针此前也在 API 17 模拟器运行。 |
| 18–19 | Did 事件可用于状态确认。设备测量待验证。 |
| 20–25 | 增加 Will 事件。设备测量待验证。 |
| 26 | Expo 示例的构建目标。历史模拟器样本记录到 Will／Did；本轮最新 HAP 尚未在 API 26 复测，当前 agent-device 只发现 API 17 模拟器。真机测量待验证。 |

依据本机 API 12 和 26 的 SDK 声明，`keyboardHeightChange` 从 API 7 提供，`getWindowAvoidArea` 与 `avoidAreaChange` 从 API 9 提供，`setKeyboardAvoidMode` 与 `RESIZE` 从 API 11 提供，`NONE` 从 API 14 提供。[Window API](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-apis-window-window/) · [ArkUI 避让模式](https://developer.huawei.com/consumer/cn/doc/harmonyos-faqs/arkui-uimana-faq-0023/)

## 独立 ArkUI 探针

| API 17 样本 | 30 次弹出 | 30 次收起 |
| --- | --- | --- |
| 高度回调 | 30 个 987 px | 30 个 0 px |
| 避让区回调 | 30 个 987 px | 30 个 0 px |
| 根布局回调 | 30 个 494.46 vp | 30 个 770.15 vp |

API 26 同样完成 30 次弹出和 30 次收起。两路回调各报告了 30 个 1099 px 和 30 个 0 px。根布局从 721.71 vp 切换到 435.71 vp。API 17 高度回调比根布局回调晚 0.50–6.56 ms，中位数 1.45 ms。API 26 早 0.91–13.18 ms，中位数 3.77 ms。两台模拟器的两路窗口回调均只观察到端点。这些时差来自回调日志，屏幕实际相位仍需录像测量。[API 17 原始样本](keyboard-sync-evidence/arkui-api17.log) · [API 26 原始样本](keyboard-sync-evidence/arkui-api26.log)

## Expo Harmony 探针

| API / 模式 | Worklet 弹出 / 收起 | RN 根视图高度 dp（收起 → 弹出） | Composer 底边 dp（收起 → 弹出） |
| --- | --- | --- | --- |
| 17 / NONE | 30 / 30 | 742.15 → 742.15 | 836.92 → 533.23 |
| 17 / RESIZE | 30 / 30 | 742.15 → 438.46 | 836.92 → 533.23 |
| 26 / NONE | 30 / 30 | 693.71 → 693.71 | 788.57 → 474.57 |
| 26 / RESIZE | 30 / 30 | 693.71 → 379.71 | 788.57 → 474.57 |

API 17 的键盘避让区顶部为 1733 px，折算为 533.23 dp。两种模式在稳定状态对齐。NONE 中 28 个保存了完整原生和 UI 数据的端点，原生高度回调到 C++ 发出事件为 0.26–0.76 ms，C++ 发出到 Worklet 为 0.04–0.85 ms，Worklet 到可测量的布局变化为 2.02–12.59 ms。系统返回键触发的收起在 RN JS 阻塞开始后约 1.71 秒进入 Worklet，早于 2.5 秒阻塞结束。RESIZE 记录到根视图尺寸变化。该尺寸回调和 RN 布局采样都未显示连续中间值，真机录像仍是系统布局驱动的验收依据。[API 17 NONE](keyboard-sync-evidence/expo-none-api17.log) · [JS 阻塞](keyboard-sync-evidence/expo-none-api17-block.log) · [API 17 RESIZE](keyboard-sync-evidence/expo-resize-api17.log)

**当前构建复测：** 曾有一份标记为 RESIZE 的临时构建实际由 CNG 生成为 `NONE`，该次样本不计入 RESIZE 数据。修正 CNG 参数后，生成的 `Index.ets` 明确设置 `KeyboardAvoidMode.RESIZE`、高度诊断源和原始事件模式。API 17 模拟器安装此 HAP 后，单次弹出记录了避让区 `987 px`、键盘顶边 `1733 px`、Worklet 位置 `303.692 dp`；根视图从 `742.154 dp` 变为 `438.462 dp`，Composer 底边从 `836.923 dp` 变为 `533.231 dp`。同一停稳截图中 Composer 紧贴键盘顶边。它验证了真实 RESIZE 构建及终点布局；窗口高度回调仍只有端点，所以不能证明动画帧同步。[当前 API 17 hilog](keyboard-sync-evidence/expo-resize-api17-current-hilog.txt) · [当前 API 17 键盘画面](keyboard-sync-evidence/expo-poc-api17-resize-keyboard.png)

API 26 的 NONE 中，窗口位置也只报告 0 与 1099 px。Will 与 Did 均可收到。59 个保留完整记录的端点中，从 C++ 发出到 Worklet 为 0.02–0.22 ms，Worklet 到可测布局变化为 3.87–30.86 ms。稳定时键盘避让区顶部为 1661 px，折算为 474.57 dp。API 26 的 RESIZE 布局采样也只观察到端点。[API 26 NONE](keyboard-sync-evidence/expo-none-api26-complete.log) · [API 26 RESIZE](keyboard-sync-evidence/expo-resize-api26.log)

### KBC 补间对照（API 17）

使用 `NONE` 保持 RN 根布局。ArkTS 在高度通知时查询键盘避让区，C++ 按 RNOH VSync 时间戳做 150 ms 线性补间，Fabric 位置事件交给 Worklet 更新 Composer 的 `translateY`。

在 OpenHarmony 5.0.5.165 模拟器上采集 3 次弹出和 3 次收起。6 次均记录到 `cppKbcStart` 和 `cppKbcFinish`。Worklet 每次收到 6–8 个中间位置和 1 个终点，首末事件相隔 137.2–143.9 ms。过渡期间记录的 42 个布局样本中，RN 根视图高度均为 742.15 dp。键盘停稳时粉色 Composer 贴住键盘顶边。agent-device 无法在该模拟器上录屏，过渡相位和掉帧仍待真机验收。[原始日志](keyboard-sync-evidence/expo-kbc-api17-hilog.txt) · [停稳截图](keyboard-sync-evidence/expo-kbc-api17-open.png)

对照 HAP SHA-256 为 `1EA5A2B982B993C31B2C5A017E3391A8C9223A4D23F1C6092028E14674BC47A4`。已核对两个 ABI 的 C++ 标记和 ArkTS 字节码标记。HAP 通过增量构建使用同一份修改后的源码，workspace HAR 已另行重建。

### 收起时 Composer 提前下落

API 26 探针中，键盘高度回调在 `keyboardWillHide` 后约 3–4 ms（中位数）就报告 0 px，距离 `keyboardDidHide` 仍约 549 ms。NONE 的 30 次和 RESIZE 的 29 次可配对样本均符合这一顺序。这段时间是生命周期事件之间的差值。若 Composer 直接用 0 px 更新位移，就会在键盘动画结束前拿到落点；具体画面领先量以同屏录像为准。用户确认提前下落发生在粉色 Expo 探针的 RESIZE 模式。该模式的 Composer 位移为 0，由系统改变 RN 布局高度。API 26 的 29 个可配对收起样本显示，RN 测得 Composer 已回到底部的时间在 WillHide 后 10.70–38.60 ms（中位数 19.65 ms），距 DidHide 还有 518.82–554.04 ms（中位数 532.86 ms）。这组数据是布局提交与生命周期回调之间的时间差。屏幕实际领先帧数仍需同屏录像。根据可见提前下落，当前 RESIZE 探针未达到同步验收标准。[ArkUI 键盘避让说明](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-universal-attributes-expand-safe-area/)

### OFFSET 对照

API 26 的同一模拟器和小艺输入法下，独立 ArkUI 探针用同一个输入框切换模式。键盘停稳时，RESIZE 的输入框底边距键盘上沿约 1 dp，OFFSET 约 8 dp。Expo 探针完成 30 次连续弹出／收起和 1 次抓图复测。窗口高度只报告 0 和 1099 px，RN 根视图高度始终约 693.71 dp，RN 测量的 Composer 底边仍为 788.57 dp。屏幕上的停稳间距约 0.3 dp，说明这些 RN 几何值没有反映系统对页面的渲染位移。[Expo OFFSET 原始日志](keyboard-sync-evidence/expo-offset-api26.log)

Expo OFFSET 收键盘时同时移动整个页面。一次同屏抓图观察到 Composer 底边为第 606 行，键盘上沿为第 624 行。抓图为 314 × 690，设备为 1256 × 2760，像素密度为 3.5，间距折算约 20.6 dp。该样本中标题区域也随页面移动。这组抓图用于确认出现空隙，未按显示刷新率连续录制。当前 OFFSET 探针未达到收起同步要求，聊天示例保持原有驱动。

### 原生 Animator 对照

用户观察到 RN 的 RESIZE 和 OFFSET 都卡顿，RESIZE 的尺寸变化看不到连续动画。已增加独立的 ANIMATOR 运行模式，使用 NONE 窗口模式和键盘库现有的原生 Animator，页面只应用收到的位置。

API 26 的两组有效样本中，Worklet 每次收起都收到 31 个中间位置，首尾位置事件跨度分别为 514 ms 和 524 ms。一次 314 × 690 的同屏采样中，Composer 底边为第 420 行，键盘上沿为第 534 行，折算约 130 dp。该次画面中 Composer 落后于键盘。原生 Animator 有连续输出，但现有曲线近似未达到同步要求。API 17 缺少当前实现依赖的 Will 动画配置，未采用这条路径。[Animator 原始日志](keyboard-sync-evidence/expo-animator-api26.log)

### C++ Auto 原生宿主 POC（API 26）

测试路由新增 `KeyboardInsetsView mode="auto"`，由同一个组件承载输入框并使用原生节点移动 Composer。收起时组件会缓存最近一次聚焦输入框底边，避免输入框先失焦就把 Composer 提前归位。

**旧路径基线：** API 26 模拟器上，ArkTS `Animator.onFrame → postMessageToCpp → C++ setTranslate` 输出了 32 个 position 和 32 个 frame 样本，跨度约 504 ms，间隔中位数 16 ms、范围 4–24 ms。2.5 秒 RN JS 阻塞期间事件仍到达 Worklet，但这条逐帧跨 ArkTS/C++ 路径仍会丢显示帧，不能解决卡顿。[旧路径日志](keyboard-sync-evidence/native-auto-api26-js-block-hilog.txt) · [收起样本日志](keyboard-sync-evidence/native-auto-api26-after-cache-hide-hilog.txt)

**新路径实现：** API 20+ 的 `keyboardWillShow/Hide` 若提供线性或 cubic Bézier 配置，ArkTS 只发送过渡起点、终点和曲线元数据；C++ 使用 `ArkUI_NativeAnimateAPI_1` 在 UI 线程驱动原生节点，每帧直接更新 `CustomNode.setTranslate`，并继续发出已有 Fabric position 事件供 Worklet 观测。快速反转会取消旧 Animator 并从最近一帧重新开始。Spring 曲线保留原 ArkTS Animator 路径；API 17 没有 Will 配置事件，因此不会启用这条新路径。它仍是测试 POC，尚未接入聊天页。

当前 debug HAP 已通过 clean `assembleHap`。检查最终 HAP 中 arm64-v8a 和 x86_64 两个 `librnoh__keyboard_insets.so`，均含 `ArkUI_NativeAnimateAPI_1`、`cppNativeStart` 和 `cppNativeFinish` 标记；`ets/modules.abc` 也包含 `nativeCurve` 与 `nativeDurationMs`。当前 HAP 已安装并启动在 API 17 模拟器；API 17 不提供此实现依赖的 Will 动画配置，因此不会触发新 Animator。此前 API 26 模拟器上的旧构建曾出现输入框获焦但系统键盘未显示，独立 ArkUI 探针也观察到相同情况。本轮 API 26 设备未连接，未能把当前 HAP 安装到 API 26；没有新路径的 `cppNativeStart/cppNativeFinish` 运行记录，不能声称原生 Animator 运行时或帧同步已经通过。[当前 API 17 键盘画面](keyboard-sync-evidence/expo-poc-api17-resize-keyboard.png) · [旧构建 API 26 输入框聚焦但无键盘](keyboard-sync-evidence/expo-poc-api26-focused-no-ime.png) · [独立 ArkUI 探针](keyboard-sync-evidence/native-probe-api26-focused-no-ime.png) · [旧路径键盘截图](keyboard-sync-evidence/native-auto-api26-after-cache-keyboard.png) · [旧路径收起截图](keyboard-sync-evidence/native-auto-api26-after-cache-hidden.png)

模拟器尚未提供可用的键盘画面，本次也没有 60 Hz／120 Hz 同屏逐帧录像。系统曲线元数据驱动的原生 Animator 仍可能与实际 IME 起始时刻或画面曲线存在偏差；在真机录制 `keyboardTopY - composerBottomY` 并达到相位差最多一帧、落位误差最多 2 dp 之前，聊天页继续保持现有驱动，不做切换。

## 构建与检查

- DevEco Studio 26 已从包内源码执行 `assembleHar`。产物的 RNOH 依赖为 `0.86.1`，兼容 API 为 17。Expo CNG 的 ohpm lock 解析到 workspace HAR 与相同 RNOH 版本。
- 该轮测量用 workspace HAR SHA-256 为 `82C1C67BBDC91E75713B95351FAA7637B90ABBD165146F04557418C615A459E3`。发现 CNG 已 autolink workspace HAR，但 OHPM 生成目录保留了此前解包的旧 C++ 源码；`ohpm install --all` 因远端 registry 缺少 workspace Reanimated 包而失败。已加入 `pnpm --filter expo-harmony-example build:harmony-hap`，先从当前 HAR 刷新生成的 OHPM 包，再 clean 构建，并验证 HAP 内两个 ABI 的原生 Animator 标记。
- 运行 `pnpm --filter expo-harmony-example build:harmony-hap` 后，Expo Harmony debug HAP clean 构建成功。CNG 生成配置为 `KeyboardAvoidMode.RESIZE`、高度来源及 `RnohKeyboardRawOnly=true`；HAP 的 API 基线为 min 17 / target 26。当前 HAP SHA-256：`D46E89C8B2E3D32E3ACC50204FA62E2D1F3C95D110BAA169EA4BA789FCED8D38`。API 17 模拟器安装、启动和真实键盘弹出均已确认；当前未连接 API 26 设备，故没有在 API 26 运行此产物的证据。
- API 12 ArkUI 探针的 assembleHap 已通过，包内 pack.info 确认为最低 API 12、target API 26。已在 API 17 和 26 模拟器运行。
- `pnpm lint:keyboard`、`pnpm --filter expo-harmony-example typecheck` 和 `pnpm --filter @ftsukic/rnoh-keyboard-insets exec tsc -p tsconfig.json --noEmit` 已通过。


## 剩余验收

- 在 API 26 设备重新连接后安装当前 HAP，并验证 API 20+ 新 Animator 产生 `cppNativeStart/cppNativeFinish` 运行日志。API 12 探针仍需要 API 12 设备运行证据。
- 在 60 Hz 和 120 Hz 真机上分别录制 RESIZE 与 Native Auto 的弹出、收起，逐帧测量 `keyboardTopY - composerBottomY`；达到相位差不超过一个实际显示帧且落位误差不超过 2 dp 后，再按计划执行每路 30 次弹出和 30 次收起。
- 驱动通过后再接入聊天页，验证短列表顶部对齐、长列表历史阅读锚点与尾部跟随、输入框增高、面板交接及快速切换。当前日志只覆盖独立探针。
