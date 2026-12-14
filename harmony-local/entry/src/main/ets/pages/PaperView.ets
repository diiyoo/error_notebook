import { promptAction, router } from '@kit.ArkUI';
import { Paper, PaperItem } from '../model/Types';
import { Store } from '../data/Store';
import { Palette, fromNow } from '../common/Theme';
import { exportPaper, itemAnswer, itemQuestion } from '../service/Paper';

interface PaperParams {
  id: string;
}

/** 试卷预览：题目按顺序排开，可切换看答案，导出成可打印的 HTML。 */
@Entry
@Component
struct PaperView {
  @State rev: number = 0;
  @State showAnswer: boolean = false;
  private data: Paper | null = null;
  // 别叫 id：ArkUI 的 CustomComponent 自带 id 属性（通用属性方法），会撞类型
  private recordId: string = '';

  aboutToAppear(): void {
    const p = router.getParams() as PaperParams;
    if (p !== null && p !== undefined) {
      this.recordId = p.id;
    }
    this.load();
  }

  private load(): void {
    for (const p of Store.instance.papers) {
      if (p.id === this.recordId) {
        this.data = p;
        break;
      }
    }
    this.rev++;
  }

  private items(): PaperItem[] {
    return this.data === null ? [] : this.data.items;
  }

  private title(): string {
    return this.data === null ? '' : this.data.title;
  }

  private createdAt(): number {
    return this.data === null ? Date.now() : this.data.createdAt;
  }

  private itemNo(it: PaperItem, idx: number): string {
    let n: number = 0;
    for (let i = 0; i <= idx; i++) {
      n++;
    }
    return n.toString();
  }

  private doExport(withAnswer: boolean): void {
    if (this.data === null) {
      return;
    }
    try {
      const path = exportPaper(this.data, withAnswer);
      promptAction.showToast({
        message: (withAnswer ? '含答案卷已导出：' : '空白卷已导出：') + path,
        duration: 6000
      });
    } catch (e) {
      promptAction.showToast({ message: '导出失败：' + (e as Error).message });
    }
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
        Text(this.showAnswer ? '隐藏答案' : '看答案')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => {
            this.showAnswer = !this.showAnswer;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 6 })

      if (this.data === null) {
        Column() {
          Text('这张试卷已经不在了')
            .fontSize(15)
            .fontColor(Palette.sub)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Column() {
          Text(this.title())
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.text)
            .width('100%')
          Text('共 ' + this.items().length + ' 题 · ' + fromNow(this.createdAt()))
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 4 })
        }
        .padding({ left: 16, right: 16, bottom: 10 })
        .alignItems(HorizontalAlign.Start)

        Scroll() {
          Column() {
            ForEach(this.items(), (it: PaperItem, idx: number) => {
              Column() {
                Row() {
                  Text(this.itemNo(it, idx) + '.')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.text)
                  Text(itemQuestion(it))
                    .fontSize(14)
                    .fontColor(Palette.text)
                    .layoutWeight(1)
                    .margin({ left: 6 })
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)

                if (this.showAnswer) {
                  Text('答案：' + (itemAnswer(it) ? itemAnswer(it) : '（空）'))
                    .fontSize(13)
                    .fontColor(Palette.primary)
                    .width('100%')
                    .margin({ top: 8 })
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .border({ width: 1, color: Palette.border })
              .margin({ bottom: 10 })
              .alignItems(HorizontalAlign.Start)
            }, (it: PaperItem, idx: number) => idx.toString() + it.kind)
          }
          .padding({ left: 14, right: 14 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)

        Row() {
          Button('导出空白卷')
            .layoutWeight(1)
            .height(44)
            .backgroundColor('#E6F2F0')
            .fontColor(Palette.primary)
            .onClick(() => {
              this.doExport(false);
            })
          Button('导出含答案')
            .layoutWeight(1)
            .height(44)
            .margin({ left: 10 })
            .backgroundColor(Palette.primary)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.doExport(true);
            })
        }
        .width('100%')
        .padding(14)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
