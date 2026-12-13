import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { Store } from '../data/Store';

/**
 * 纯本地版入口：先把本地数据库准备好，再加载界面。
 * 没有任何网络初始化，断网也照常启动。
 */
export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'CuotiLocal', 'onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    Store.instance.init(this.context)
      .then(() => {
        windowStage.loadContent('pages/Index', (err) => {
          if (err.code) {
            hilog.error(0x0000, 'CuotiLocal', 'loadContent failed: %{public}s', JSON.stringify(err));
          }
        });
      })
      .catch((e: Error) => {
        hilog.error(0x0000, 'CuotiLocal', 'db init failed: %{public}s', e.message);
        // 数据库没起来也让界面能显示，用户至少能看到"我的"页里的提示
        windowStage.loadContent('pages/Index', (err) => {
          if (err.code) {
            hilog.error(0x0000, 'CuotiLocal', 'loadContent failed: %{public}s', JSON.stringify(err));
          }
        });
      });
  }
}
