import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';

// ↓↓↓ 改成你自己 NAS 的局域网地址：http://<NAS 的 IP>:<端口>/  （末尾的斜杠别丢）
// 例：家里 NAS 是 192.168.1.50、端口用默认 8099，就写 'http://192.168.1.50:8099/'
const NAS_URL: string = 'http://192.168.1.100:8099/';

@Entry
@Component
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();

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
      Web({ src: NAS_URL, controller: this.controller })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .databaseAccess(true)
        .fileAccess(true)
        .imageAccess(true)
        .mixedMode(MixedMode.All)
        .zoomAccess(false)
        .onPageEnd(() => {
          console.info('Cuoti page loaded');
        })
        .onConsole((event) => {
          console.info(`[web] ${event.message.getMessage()}`);
          return false;
        })
        .onErrorReceive((event) => {
          console.error(`Cuoti load failed: ${event.error.getErrorInfo()}`);
          promptAction.showToast({ message: '连不上 NAS，确认手机和 NAS 在同一个 Wi-Fi' });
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
