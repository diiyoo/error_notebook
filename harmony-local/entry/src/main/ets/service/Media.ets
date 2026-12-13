import { camera, cameraPicker } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Store } from '../data/Store';

/**
 * 把选回来的照片复制进应用沙箱，返回沙箱内的绝对路径。
 *
 * 不直接引用系统相册的 URI：那个授权是临时的，重启后可能失效，
 * 而错题照片要长期保存。
 */
function copyIntoApp(uri: string): string {
  const dir: string = Store.instance.photoDir();
  const dest: string = dir + '/p_' + Date.now() + '_' + Math.floor(Math.random() * 1000) + '.jpg';
  const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
  try {
    fs.copyFileSync(src.fd, dest);
  } finally {
    fs.closeSync(src);
  }
  return dest;
}

/** 调系统相机拍一张。用户取消时返回空串。 */
export async function takePhoto(ctx: common.UIAbilityContext): Promise<string> {
  const profile: cameraPicker.PickerProfile = {
    cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
  };
  const res = await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
  if (res.resultCode !== 0 || !res.resultUri) {
    return '';
  }
  return copyIntoApp(res.resultUri);
}

/** 从相册选一张。用户取消时返回空串。 */
export async function pickFromAlbum(ctx: common.UIAbilityContext): Promise<string> {
  const picker = new photoAccessHelper.PhotoViewPicker();
  const options: photoAccessHelper.PhotoSelectOptions = {
    MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
    maxSelectNumber: 1
  };
  const sel = await picker.select(options);
  if (sel.photoUris === null || sel.photoUris === undefined || sel.photoUris.length === 0) {
    return '';
  }
  return copyIntoApp(sel.photoUris[0]);
}

/** 读成 base64（不带 data: 前缀），给视觉模型用。 */
export function toBase64(path: string): string {
  const st = fs.statSync(path);
  if (st.size === 0) {
    throw new Error('照片是空的，重新拍一张');
  }
  const buf = new ArrayBuffer(st.size);
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  try {
    fs.readSync(file.fd, buf);
  } finally {
    fs.closeSync(file);
  }
  const helper = new util.Base64Helper();
  return helper.encodeToStringSync(new Uint8Array(buf));
}

/** 删除不再引用的照片。 */
export function removePhoto(path: string): void {
  if (!path) {
    return;
  }
  try {
    fs.unlinkSync(path);
  } catch (e) {
    // 文件可能已经不在，忽略
  }
}
