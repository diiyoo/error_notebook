import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';

/**
 * 纯本机版入口：一个 ArkWeb 壳加载 rawfile 里的 web/（和 NAS 版同一套页面）。
 * 数据在 WebView 的 IndexedDB 里，不需要任何网络。
 */
export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'CuotiLocal', 'onCreate');
    // 允许用 Chrome DevTools / CDP 调试 WebView（hdc fport 后连 9222）
    webview.WebviewController.setWebDebuggingAccess(true);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'CuotiLocal', 'loadContent failed: %{public}s', JSON.stringify(err));
      }
    });
  }
}
