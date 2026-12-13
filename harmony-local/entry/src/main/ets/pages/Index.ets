import { BooksPage } from './BooksPage';
import { CapturePage } from './CapturePage';
import { PapersPage } from './PapersPage';
import { SettingsPage } from './SettingsPage';
import { Palette } from '../common/Theme';

const TAB_TITLES: string[] = ['错题本', '拍题', '试卷', '我的'];

@Entry
@Component
struct Index {
  @State current: number = 0;
  private controller: TabsController = new TabsController();

  @Builder
  private tabBar(title: string, index: number) {
    Column() {
      Text(title)
        .fontSize(12)
        .fontWeight(this.current === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.current === index ? Palette.primary : Palette.sub)
    }
    .width('100%')
    .height(52)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      Row() {
        Text(TAB_TITLES[this.current])
          .fontSize(19)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.text)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 6 })
      .backgroundColor(Palette.bg)

      Tabs({ barPosition: BarPosition.End, index: this.current, controller: this.controller }) {
        TabContent() {
          BooksPage()
        }
        .tabBar(this.tabBar(TAB_TITLES[0], 0))

        TabContent() {
          CapturePage()
        }
        .tabBar(this.tabBar(TAB_TITLES[1], 1))

        TabContent() {
          PapersPage()
        }
        .tabBar(this.tabBar(TAB_TITLES[2], 2))

        TabContent() {
          SettingsPage()
        }
        .tabBar(this.tabBar(TAB_TITLES[3], 3))
      }
      .layoutWeight(1)
      .barHeight(52)
      .scrollable(false)
      .onChange((index: number) => {
        this.current = index;
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
