import { promptAction, router } from '@kit.ArkUI';
import { Paper } from '../model/Types';
import { Store } from '../data/Store';
import { Palette, fromNow } from '../common/Theme';

interface PaperRoute {
  id: string;
}

/** 试卷列表：点开看内容、导出；长按/右侧按钮删除。 */
@Component
export struct PapersPage {
  @State papers: Paper[] = [];
  private off: () => void = () => {
  };

  aboutToAppear(): void {
    this.pull();
    this.off = Store.instance.onChange(() => this.pull());
  }

  aboutToDisappear(): void {
    this.off();
  }

  private pull(): void {
    this.papers = Store.instance.papers.slice();
  }

  private confirmDelete(p: Paper): void {
    AlertDialog.show({
      title: '删除试卷',
      message: '「' + p.title + '」会被删掉，错题本身不受影响。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: Palette.danger,
        action: () => {
          this.remove(p);
        }
      }
    });
  }

  private async remove(p: Paper): Promise<void> {
    await Store.instance.removePaper(p.id);
    promptAction.showToast({ message: '已删除' });
  }

  build() {
    Column() {
      if (this.papers.length === 0) {
        Column() {
          Text('还没有试卷')
            .fontSize(16)
            .fontColor(Palette.text)
          Text('在「错题本」里勾几道题，点「组卷」')
            .fontSize(13)
            .fontColor(Palette.sub)
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.papers, (p: Paper) => {
            ListItem() {
              Row() {
                Column() {
                  Text(p.title)
                    .fontSize(15)
                    .fontColor(Palette.text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(p.items.length + ' 题 · ' + fromNow(p.createdAt))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .margin({ top: 6 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('删除')
                  .fontSize(12)
                  .height(30)
                  .backgroundColor('#FDF2F2')
                  .fontColor(Palette.danger)
                  .margin({ left: 8 })
                  .onClick(() => {
                    this.confirmDelete(p);
                  })
              }
              .width('100%')
              .padding(14)
              .backgroundColor(Palette.card)
              .borderRadius(14)
              .border({ width: 1, color: Palette.border })
              .margin({ bottom: 10 })
              .onClick(() => {
                const route: PaperRoute = { id: p.id };
                router.pushUrl({ url: 'pages/PaperView', params: route });
              })
            }
          }, (p: Paper) => p.id)
        }
        .layoutWeight(1)
        .padding({ left: 14, right: 14, top: 12 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
