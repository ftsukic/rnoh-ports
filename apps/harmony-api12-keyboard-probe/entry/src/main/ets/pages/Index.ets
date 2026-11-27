import { KeyboardAvoidMode } from '@ohos.arkui.UIContext';
import systemDateTime from '@ohos.systemDateTime';
import deviceInfo from '@ohos.deviceInfo';

@Entry
@Component
struct Index {
  @State private useOffset: boolean = false;

  private applyAvoidMode(): void {
    const mode = this.useOffset ? KeyboardAvoidMode.OFFSET : KeyboardAvoidMode.RESIZE;
    this.getUIContext().setKeyboardAvoidMode(mode);
    const timeNs = systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true);
    console.info("[RnohKeyboardProbe] stage=mode timeNs=" + timeNs + " mode=" + (this.useOffset ? "offset" : "resize"));
  }
  aboutToAppear(): void {
    this.applyAvoidMode();
  }

  build() {
    Column() {
      Text((this.useOffset ? 'OFFSET' : 'RESIZE') + ' · API ' + deviceInfo.sdkApiVersion).padding(12)
      Button(this.useOffset ? 'Switch to RESIZE' : 'Switch to OFFSET')
        .onClick(() => {
          this.useOffset = !this.useOffset;
          this.applyAvoidMode();
        })
      Blank()
      TextInput({ placeholder: 'Probe input' })
        .height(52)
        .backgroundColor('#FF00A8')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
    .onSizeChange((_oldSize: SizeResult, newSize: SizeResult) => {
      const timeNs = systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true);
      console.info(`[RnohKeyboardProbe] stage=layout timeNs=${timeNs} rootHeightVp=${newSize.height}`);
    })
  }
}
