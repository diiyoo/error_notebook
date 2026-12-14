import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';

/** 原生桥的返回格式 */
interface BridgeResult {
  status?: number;
  body?: string;
  error?: string;
}

/**
 * 原生网络桥：给页面里的 AI 请求用。
 * ArcWeb 的 fetch 受 CORS 限制，很多 OpenAI 兼容接口不放行；走原生 http 就没这个问题。
 * 页面里调用：await window.cuotiNative.post(url, headersJson, body) → JSON 字符串
 */
class CuotiBridge {
  async post(url: string, headersJson: string, body: string): Promise<string> {
    const req = http.createHttp();
    try {
      const header: Record<string, string> = JSON.parse(headersJson) as Record<string, string>;
      const res = await req.request(url, {
        method: http.RequestMethod.POST,
        header: header,
        extraData: body,
        connectTimeout: 30000,
        readTimeout: 240000
      });
      let text: string = '';
      if (typeof res.result === 'string') {
        text = res.result as string;
      }
      const out: BridgeResult = { status: res.responseCode, body: text };
      return JSON.stringify(out);
    } catch (e) {
      const err: BridgeResult = { error: (e as Error).message };
      return JSON.stringify(err);
    } finally {
      req.destroy();
    }
  }
}

/**
 * 错题训练 · 纯本机版。
 *
 * 界面就是 web/ 那一套（原样打包进 rawfile/web），这里只是一个 ArkWeb 壳：
 * 数据存在 WebView 的 IndexedDB 里，不再连 NAS。
 */
@Entry
@Component
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: CuotiBridge = new CuotiBridge();

  /** 拍照还是相册：用系统弹窗问一句。 */
  private chooseSource(): Promise<string> {
    return new Promise<string>((resolve: (v: string) => void) => {
      AlertDialog.show({
        title: '添加题目照片',
        message: '拍一张，或从相册里选一张',
        autoCancel: true,
        primaryButton: {
          value: '拍照',
          action: () => resolve('camera')
        },
        secondaryButton: {
          value: '从相册选',
          action: () => resolve('gallery')
        },
        cancel: () => resolve('')
      });
    });
  }

  private async pickPhoto(): Promise<string> {
    const source = await this.chooseSource();
    if (source === 'camera') {
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        const res = await cameraPicker.pick(ctx,
          [cameraPicker.PickerMediaType.PHOTO],
          { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK });
        return res.resultUri === undefined ? '' : res.resultUri;
      } catch (err) {
        const e = err as BusinessError;
        console.error(`Cuoti camera failed code=${e.code} msg=${e.message}`);
        return '';
      }
    }
    if (source === 'gallery') {
      try {
        const options = new photoAccessHelper.PhotoSelectOptions();
        options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
        options.maxSelectNumber = 1;
        const picker = new photoAccessHelper.PhotoViewPicker();
        const res = await picker.select(options);
        return res.photoUris.length > 0 ? res.photoUris[0] : '';
      } catch (err) {
        const e = err as BusinessError;
        console.error(`Cuoti gallery failed code=${e.code} msg=${e.message}`);
        return '';
      }
    }
    return '';
  }

  onBackPress(): boolean {
    if (this.controller.accessBackward()) {
      this.controller.backward();
      return true;
    }
    // 根页面也别让系统直接退出：误触返回时留在应用里，退出交给上滑手势
    return true;
  }

  build() {
    Column() {
      Web({ src: $rawfile('web/index.html'), controller: this.controller })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .databaseAccess(true)
        .fileAccess(true)
        .imageAccess(true)
        .mixedMode(MixedMode.All)
        .zoomAccess(false)
        .javaScriptProxy({
          object: this.bridge,
          name: 'cuotiNative',
          methodList: ['post'],
          controller: this.controller,
          asyncMethodList: ['post']
        })
        .onPageEnd(() => {
          console.info('Cuoti local page loaded');
        })
        .onConsole((event) => {
          console.info(`[web] ${event.message.getMessage()}`);
          return false;
        })
        .onErrorReceive((event) => {
          console.error(`Cuoti local load failed: ${event.error.getErrorInfo()}`);
          promptAction.showToast({ message: '页面加载失败' });
        })
        .onShowFileSelector((event) => {
          // 网页里的 <input type=file> 会走到这里：拍照/相册选完后把 URI 交给网页
          this.pickPhoto().then((uri: string) => {
            try {
              event.result.handleFileList(uri === '' ? [] : [uri]);
            } catch (err) {
              const e = err as BusinessError;
              console.error(`Cuoti handleFileList failed code=${e.code} msg=${e.message}`);
            }
          }).catch((err: BusinessError) => {
            console.error(`Cuoti pick photo failed code=${err.code} msg=${err.message}`);
            try {
              event.result.handleFileList([]);
            } catch (e2) {
              console.error('Cuoti handle empty list failed');
            }
          });
          return true;
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FAF9F6')
  }
}
