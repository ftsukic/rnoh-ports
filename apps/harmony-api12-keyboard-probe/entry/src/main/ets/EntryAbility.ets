import UIAbility from '@ohos.app.ability.UIAbility';
import window from '@ohos.window';
import systemDateTime from '@ohos.systemDateTime';
import deviceInfo from '@ohos.deviceInfo';

export default class EntryAbility extends UIAbility {
  private mainWindow?: window.Window;
  private sequence = 0;
  private readonly onHeight = (heightPx: number): void => {
    this.trace('height', heightPx);
  };
  private readonly onArea = (event: window.AvoidAreaOptions): void => {
    if (event.type === window.AvoidAreaType.TYPE_KEYBOARD) {
      this.trace('area', event.area.bottomRect.height, event.area.bottomRect.top);
    }
  };

  private trace(source: string, heightPx: number, topPx: number = -1): void {
    const timeNs = systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true);
    console.info(`[RnohKeyboardProbe] stage=window source=${source} seq=${++this.sequence} timeNs=${timeNs} api=${deviceInfo.sdkApiVersion} heightPx=${heightPx} topPx=${topPx}`);
  }

  async onWindowStageCreate(stage: window.WindowStage): Promise<void> {
    const mainWindow = await stage.getMainWindow();
    this.mainWindow = mainWindow;
    mainWindow.on('keyboardHeightChange', this.onHeight);
    mainWindow.on('avoidAreaChange', this.onArea);
    const initialArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD);
    this.trace('initialArea', initialArea.bottomRect.height, initialArea.bottomRect.top);
    await stage.loadContent('pages/Index');
  }

  onWindowStageDestroy(): void {
    this.mainWindow?.off('keyboardHeightChange', this.onHeight);
    this.mainWindow?.off('avoidAreaChange', this.onArea);
    this.mainWindow = undefined;
  }
}
