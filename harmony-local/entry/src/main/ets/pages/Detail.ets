import { promptAction, router } from '@kit.ArkUI';
import { Mistake, SimilarQuestion } from '../model/Types';
import { Store } from '../data/Store';
import { Palette, fromNow, subjectColor } from '../common/Theme';
import { analyze } from '../service/Ai';

interface DetailParams {
  id: string;
}

/**
 * 错题详情。
 *
 * 用 @State rev 做重绘信号：数据本体放在普通字段里，
 * 解析完成后改 rev 就能把新内容刷出来。
 */
@Entry
@Component
struct Detail {
  @State rev: number = 0;
  @State parsed: boolean = false;
  @State busy: boolean = false;
  @State busyText: string = '';
  private data: Mistake | null = null;
  // 别叫 id：ArkUI 的 CustomComponent 自带 id 属性（通用属性方法），会撞类型
  private mistakeId: string = '';

  aboutToAppear(): void {
    const p = router.getParams() as DetailParams;
    if (p !== null && p !== undefined) {
      this.mistakeId = p.id;
    }
    this.load();
  }

  private load(): void {
    this.data = Store.instance.findMistake(this.mistakeId);
    this.rev++;
  }

  private subject(): string {
    return this.data === null ? '' : this.data.subject;
  }

  private question(): string {
    return this.data === null ? '' : this.data.question;
  }

  private answer(): string {
    return this.data === null ? '' : this.data.answer;
  }

  private steps(): string[] {
    return this.data === null ? [] : this.data.steps;
  }

  private knowledge(): string[] {
    return this.data === null ? [] : this.data.knowledge;
  }

  private similar(): SimilarQuestion[] {
    return this.data === null ? [] : this.data.similar;
  }

  private photoPath(): string {
    return this.data === null ? '' : this.data.photoPath;
  }

  private tag(): string {
    return this.data === null ? '' : this.data.tag;
  }

  private async doParse(): Promise<void> {
    const m = this.data;
    if (m === null) {
      return;
    }
    this.busy = true;
    this.busyText = '解析中…';
    try {
      const cfg = await Store.instance.loadAiConfig();
      const r = await analyze(cfg, m.subject, m.question);
      m.steps = r.steps;
      m.answer = r.answer;
      m.knowledge = r.knowledge;
      m.similar = r.similar;
      await Store.instance.saveMistake(m);
      this.load();
      this.parsed = true;
      promptAction.showToast({ message: '解析完成' });
    } catch (e) {
      promptAction.showToast({ message: (e as Error).message, duration: 4000 });
    } finally {
      this.busy = false;
      this.busyText = '';
    }
  }

  private confirmDelete(): void {
    const m = this.data;
    if (m === null) {
      return;
    }
    AlertDialog.show({
      title: '删除这道题',
      message: '照片也会一起删掉，不能恢复。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: Palette.danger,
        action: () => {
          this.remove(m);
        }
      }
    });
  }

  private async remove(m: Mistake): Promise<void> {
    await Store.instance.removeMistake(m.id);
    router.back();
  }

  @Builder
  private sectionTitle(t: string) {
    Text(t)
      .fontSize(12)
      .fontColor(Palette.sub)
      .width('100%')
      .margin({ top: 18, bottom: 6 })
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => {
            router.back();
          })
        Blank()
        Text('删除')
          .fontSize(14)
          .fontColor(Palette.danger)
          .onClick(() => {
            this.confirmDelete();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 6 })

      if (this.data === null) {
        Column() {
          Text('这道题已经不在了')
            .fontSize(15)
            .fontColor(Palette.sub)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            Row() {
              Text(this.subject())
                .fontSize(11)
                .fontColor('#FFFFFF')
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .backgroundColor(subjectColor(this.subject()))
                .borderRadius(6)
              if (this.tag()) {
                Text(this.tag())
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .margin({ left: 8 })
              }
              Blank()
              Text(fromNow(this.data === null ? Date.now() : this.data.updatedAt))
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            if (this.photoPath()) {
              Image('file://' + this.photoPath())
                .width('100%')
                .height(220)
                .objectFit(ImageFit.Contain)
                .backgroundColor('#00000008')
                .borderRadius(14)
                .margin({ top: 10 })
            }

            this.sectionTitle('题目')
            Text(this.question() ? this.question() : '（没有题干文字）')
              .fontSize(15)
              .fontColor(Palette.text)
              .width('100%')

            if (this.steps().length === 0 && !this.answer()) {
              Column() {
                Text('还没有解析')
                  .fontSize(13)
                  .fontColor(Palette.sub)
                Button(this.busy ? this.busyText : 'AI 解析这道题')
                  .height(42)
                  .width('100%')
                  .margin({ top: 12 })
                  .enabled(!this.busy)
                  .backgroundColor(Palette.primary)
                  .fontColor('#FFFFFF')
                  .onClick(() => {
                    this.doParse();
                  })
              }
              .width('100%')
              .margin({ top: 12 })
              .padding(14)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .border({ width: 1, color: Palette.border })
            } else {
              this.sectionTitle('分步解答')
              ForEach(this.steps(), (s: string, idx: number) => {
                Row() {
                  Text((idx + 1).toString())
                    .fontSize(12)
                    .fontColor('#FFFFFF')
                    .width(20)
                    .height(20)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(Palette.primary)
                    .borderRadius(10)
                  Text(s)
                    .fontSize(14)
                    .fontColor(Palette.text)
                    .layoutWeight(1)
                    .margin({ left: 10 })
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .margin({ bottom: 10 })
              }, (s: string, idx: number) => idx.toString() + s)

              this.sectionTitle('答案')
              Text(this.answer() ? this.answer() : '（AI 没给答案）')
                .fontSize(15)
                .fontColor(Palette.primary)
                .width('100%')

              if (this.knowledge().length > 0) {
                this.sectionTitle('知识点')
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.knowledge(), (k: string) => {
                    Text(k)
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .backgroundColor('#E6F2F0')
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .borderRadius(10)
                      .margin({ right: 8, bottom: 8 })
                  }, (k: string) => k)
                }
                .width('100%')
              }

              if (this.similar().length > 0) {
                this.sectionTitle('相似变式')
                ForEach(this.similar(), (s: SimilarQuestion, idx: number) => {
                  Column() {
                    Text('变式 ' + (idx + 1).toString())
                      .fontSize(11)
                      .fontColor(Palette.sub)
                      .width('100%')
                    Text(s.question)
                      .fontSize(14)
                      .fontColor(Palette.text)
                      .width('100%')
                      .margin({ top: 4 })
                    Text('答案：' + s.answer)
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .width('100%')
                      .margin({ top: 6 })
                  }
                  .width('100%')
                  .padding(12)
                  .backgroundColor('#FFFFFF')
                  .borderRadius(12)
                  .border({ width: 1, color: Palette.border })
                  .margin({ bottom: 10 })
                  .alignItems(HorizontalAlign.Start)
                }, (s: SimilarQuestion, idx: number) => idx.toString())
              }

              Button(this.busy ? this.busyText : '重新解析')
                .width('100%')
                .height(42)
                .margin({ top: 8, bottom: 30 })
                .enabled(!this.busy)
                .backgroundColor('#E6F2F0')
                .fontColor(Palette.primary)
                .onClick(() => {
                  this.doParse();
                })
            }
          }
          .padding({ left: 16, right: 16 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
