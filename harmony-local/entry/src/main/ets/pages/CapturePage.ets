import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Mistake, SUBJECTS } from '../model/Types';
import { Store } from '../data/Store';
import { Palette } from '../common/Theme';
import { pickFromAlbum, removePhoto, takePhoto, toBase64 } from '../service/Media';
import { ocr } from '../service/Ai';

/** 拍题：拍照 / 相册 / 手打，识题，然后存进错题本。 */
@Component
export struct CapturePage {
  @State photoPath: string = '';
  @State question: string = '';
  @State tag: string = '';
  @State subject: string = SUBJECTS[0];
  @State busy: boolean = false;
  @State busyText: string = '';

  private ctx(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private async shoot(): Promise<void> {
    try {
      const p = await takePhoto(this.ctx());
      if (p) {
        this.photoPath = p;
      }
    } catch (e) {
      promptAction.showToast({ message: '拍照失败：' + (e as Error).message });
    }
  }

  private async album(): Promise<void> {
    try {
      const p = await pickFromAlbum(this.ctx());
      if (p) {
        this.photoPath = p;
      }
    } catch (e) {
      promptAction.showToast({ message: '选图失败：' + (e as Error).message });
    }
  }

  private dropPhoto(): void {
    removePhoto(this.photoPath);
    this.photoPath = '';
  }

  private async recognize(): Promise<void> {
    if (!this.photoPath) {
      promptAction.showToast({ message: '先拍一张或从相册选一张' });
      return;
    }
    this.busy = true;
    this.busyText = '识别中…';
    try {
      const cfg = await Store.instance.loadAiConfig();
      const b64 = toBase64(this.photoPath);
      const text = await ocr(cfg, b64);
      this.question = text;
      promptAction.showToast({ message: '识别好了，检查一下再保存' });
    } catch (e) {
      promptAction.showToast({ message: (e as Error).message, duration: 4000 });
    } finally {
      this.busy = false;
      this.busyText = '';
    }
  }

  private async save(): Promise<void> {
    const q = this.question.trim();
    if (!q && !this.photoPath) {
      promptAction.showToast({ message: '至少要有一张照片或一段题干' });
      return;
    }
    const now = Date.now();
    const m: Mistake = {
      id: Store.instance.newId('mk'),
      subject: this.subject,
      tag: this.tag.trim(),
      question: q,
      answer: '',
      steps: [],
      knowledge: [],
      similar: [],
      photoPath: this.photoPath,
      createdAt: now,
      updatedAt: now
    };
    await Store.instance.saveMistake(m);
    promptAction.showToast({ message: '已存进错题本' });
    this.photoPath = '';
    this.question = '';
    this.tag = '';
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          // 照片
          if (this.photoPath) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image('file://' + this.photoPath)
                .width('100%')
                .height(240)
                .objectFit(ImageFit.Contain)
                .backgroundColor('#00000008')
                .borderRadius(14)
              Text('移除')
                .fontSize(12)
                .fontColor('#FFFFFF')
                .backgroundColor('#00000080')
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .borderRadius(10)
                .margin(8)
                .onClick(() => {
                  this.dropPhoto();
                })
            }
            .width('100%')
          } else {
            Column() {
              Text('还没有照片')
                .fontSize(13)
                .fontColor(Palette.sub)
              Row() {
                Button('拍照')
                  .height(38)
                  .fontSize(14)
                  .backgroundColor(Palette.primary)
                  .fontColor('#FFFFFF')
                  .onClick(() => {
                    this.shoot();
                  })
                Button('从相册选')
                  .height(38)
                  .fontSize(14)
                  .backgroundColor('#F1F0EC')
                  .fontColor(Palette.text)
                  .margin({ left: 10 })
                  .onClick(() => {
                    this.album();
                  })
              }
              .margin({ top: 12 })
            }
            .width('100%')
            .height(160)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#FFFFFF')
            .borderRadius(14)
            .border({ width: 1, color: Palette.border })
          }

          if (this.photoPath) {
            Row() {
              Button(this.busy ? this.busyText : '识别文字')
                .height(36)
                .fontSize(13)
                .enabled(!this.busy)
                .backgroundColor('#E6F2F0')
                .fontColor(Palette.primary)
                .onClick(() => {
                  this.recognize();
                })
              Blank()
              Button('重拍')
                .height(36)
                .fontSize(13)
                .backgroundColor('#F1F0EC')
                .fontColor(Palette.text)
                .onClick(() => {
                  this.shoot();
                })
            }
            .width('100%')
            .margin({ top: 10 })
          }

          // 题干
          Text('题干（可以手打，也可以先识别再改）')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 18, bottom: 6 })
          TextArea({ placeholder: '把题目写在这里…', text: this.question })
            .height(150)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .onChange((v: string) => {
              this.question = v;
            })

          // 科目
          Text('科目')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 18, bottom: 6 })
          Scroll() {
            Row() {
              ForEach(SUBJECTS, (s: string) => {
                Text(s)
                  .fontSize(13)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .borderRadius(14)
                  .fontColor(this.subject === s ? '#FFFFFF' : Palette.sub)
                  .backgroundColor(this.subject === s ? Palette.primary : '#F1F0EC')
                  .margin({ right: 8 })
                  .onClick(() => {
                    this.subject = s;
                  })
              }, (s: string) => s)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')

          // 标签
          Text('标签（可选，逗号分隔）')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 18, bottom: 6 })
          TextInput({ placeholder: '例：一元二次方程, 易错', text: this.tag })
            .height(42)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .onChange((v: string) => {
              this.tag = v;
            })

          Button(this.photoPath ? '保存（带照片）' : '保存')
            .width('100%')
            .height(46)
            .margin({ top: 24, bottom: 24 })
            .backgroundColor(Palette.primary)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.save();
            })
        }
        .padding({ left: 14, right: 14, top: 12 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
