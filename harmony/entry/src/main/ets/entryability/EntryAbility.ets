import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { NetEnv } from '../common/NetEnv';

/**
 * 错题训练 · 鸿蒙壳：用 ArkWeb 加载 NAS 上的网页。
 * 数据和 AI 都在 NAS 上，手机只负责显示、拍照和把照片交给网页。
 */
export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 手机同时开移动数据 + Wi-Fi 时，默认网络可能是蜂窝网，连不到 192.168.x.x
    NetEnv.ensureWifiBound();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'Cuoti', 'loadContent failed: %{public}s', JSON.stringify(err));
      }
    });
  }
}
