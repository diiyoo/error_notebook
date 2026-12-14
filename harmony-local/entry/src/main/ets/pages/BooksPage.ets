import { promptAction, router } from '@kit.ArkUI';
import { Mistake, Paper, SUBJECTS } from '../model/Types';
import { Store } from '../data/Store';
import { Palette, fromNow, subjectColor } from '../common/Theme';
import { analyze } from '../service/Ai';
import { buildItems, makeTitle } from '../service/Paper';

interface MistakeRoute {
  id: string;
}

/** 错题本：列表 + 搜索 + 科目筛选 + 多选后去解析/组卷。 */
@Component
export struct BooksPage {
  @State all: Mistake[] = [];
  @State keyword: string = '';
  @State subject: string = '全部';
  @State selected: string[] = [];
  @State busy: boolean = false;
  @State busyText: string = '';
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
    this.all = Store.instance.mistakes.slice();
    const kept: string[] = [];
    for (const id of this.selected) {
      if (Store.instance.findMistake(id) !== null) {
        kept.push(id);
      }
    }
    if (kept.length !== this.selected.length) {
      this.selected = kept;
    }
  }

  private subjects(): string[] {
    const out: string[] = ['全部'];
    for (const s of SUBJECTS) {
      out.push(s);
    }
    return out;
  }

  private visible(): Mistake[] {
    const kw: string = this.keyword.trim().toLowerCase();
    const out: Mistake[] = [];
    for (const m of this.all) {
      if (this.subject !== '全部' && m.subject !== this.subject) {
        continue;
      }
      if (kw) {
        const hay: string = (m.question + ' ' + m.tag + ' ' + m.answer).toLowerCase();
        if (!hay.includes(kw)) {
          continue;
        }
      }
      out.push(m);
    }
    return out;
  }

  private toggle(id: string): void {
    const i = this.selected.indexOf(id);
    if (i >= 0) {
      const next: string[] = this.selected.slice();
      next.splice(i, 1);
      this.selected = next;
    } else {
      this.selected = this.selected.concat([id]);
    }
  }

  private selectedMistakes(): Mistake[] {
    const out: Mistake[] = [];
    for (const id of this.selected) {
      const m = Store.instance.findMistake(id);
      if (m !== null) {
        out.push(m);
      }
    }
    return out;
  }

  private async parseSelected(): Promise<void> {
    const list: Mistake[] = this.selectedMistakes();
    if (list.length === 0) {
      return;
    }
    const cfg = await Store.instance.loadAiConfig();
    this.busy = true;
    let ok: number = 0;
    let fail: number = 0;
    let lastErr: string = '';
    for (let i = 0; i < list.length; i++) {
      const m: Mistake = list[i];
      this.busyText = '解析 ' + (i + 1) + '/' + list.length;
      try {
        const r = await analyze(cfg, m.subject, m.question);
        m.steps = r.steps;
        m.answer = r.answer;
        m.knowledge = r.knowledge;
        m.similar = r.similar;
        await Store.instance.saveMistake(m);
        ok++;
      } catch (e) {
        fail++;
        lastErr = (e as Error).message;
      }
    }
    this.busy = false;
    this.busyText = '';
    promptAction.showToast({
      message: fail === 0 ? ('已解析 ' + ok + ' 道') : ('成功 ' + ok + ' 道，失败 ' + fail + ' 道：' + lastErr),
      duration: 4000
    });
    if (ok > 0) {
      this.selected = [];
    }
  }

  private async makePaper(): Promise<void> {
    const list: Mistake[] = this.selectedMistakes();
    if (list.length === 0) {
      return;
    }
    const paper: Paper = {
      id: Store.instance.newId('paper'),
      title: makeTitle(),
      items: buildItems(list, true),
      createdAt: Date.now()
    };
    await Store.instance.savePaper(paper);
    this.selected = [];
    promptAction.showToast({ message: '已生成试卷，共 ' + paper.items.length + ' 题' });
    const route: MistakeRoute = { id: paper.id };
    router.pushUrl({ url: 'pages/PaperView', params: route });
  }

  @Builder
  private chip(label: string) {
    Text(label)
      .fontSize(13)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .fontColor(this.subject === label ? '#FFFFFF' : Palette.sub)
      .backgroundColor(this.subject === label ? Palette.primary : '#F1F0EC')
      .onClick(() => {
        this.subject = label;
      })
  }

  @Builder
  private card(m: Mistake) {
    Row() {
      Column() {
        Row() {
          Text(m.subject)
            .fontSize(11)
            .fontColor('#FFFFFF')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .backgroundColor(subjectColor(m.subject))
            .borderRadius(6)
          if (m.tag) {
            Text(m.tag)
              .fontSize(11)
              .fontColor(Palette.sub)
              .margin({ left: 6 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Blank()
          if (m.steps.length > 0) {
            Text('已解析')
              .fontSize(11)
              .fontColor(Palette.primary)
          }
        }
        .width('100%')

        Text(m.question ? m.question : '（只有照片，没有题干文字）')
          .fontSize(15)
          .fontColor(Palette.text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 8 })

        Row() {
          Text(fromNow(m.updatedAt))
            .fontSize(11)
            .fontColor(Palette.sub)
          Blank()
          if (m.similar.length > 0) {
            Text(m.similar.length.toString() + ' 道变式')
              .fontSize(11)
              .fontColor(Palette.sub)
          }
        }
        .width('100%')
        .margin({ top: 8 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        const route: MistakeRoute = { id: m.id };
        router.pushUrl({ url: 'pages/Detail', params: route });
      })

      // 不用 Checkbox：它的 .select() 变化会反过来触发 onChange，
      // 清空选中后回列表时会把它又勾回去（State changed during render）。
      // 用一个纯展示的圆点，点击只由 out 侧的 onClick 驱动。
      Text(this.selected.includes(m.id) ? '✓' : '')
        .fontSize(14)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width(24)
        .height(24)
        .borderRadius(12)
        .border({ width: 1.5, color: Palette.primary })
        .backgroundColor(this.selected.includes(m.id) ? Palette.primary : '#00000000')
        .margin({ left: 10 })
        .onClick(() => {
          this.toggle(m.id);
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.card)
    .borderRadius(14)
    .border({ width: 1, color: Palette.border })
    .margin({ bottom: 10 })
  }

  build() {
    Column() {
      Row() {
        TextInput({ placeholder: '搜索题干 / 标签 / 答案', text: this.keyword })
          .layoutWeight(1)
          .height(40)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .fontSize(14)
          .onChange((v: string) => {
            this.keyword = v;
          })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 8 })

      Scroll() {
        Row() {
          ForEach(this.subjects(), (s: string) => {
            this.chip(s)
          }, (s: string) => s)
        }
        .padding({ left: 14, right: 14 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: 10 })

      if (this.visible().length === 0) {
        Column() {
          Text('还没有错题')
            .fontSize(16)
            .fontColor(Palette.text)
          Text('去「拍题」把第一道题存进来')
            .fontSize(13)
            .fontColor(Palette.sub)
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.visible(), (m: Mistake) => {
            ListItem() {
              this.card(m)
            }
          }, (m: Mistake) => m.id + m.updatedAt.toString())
        }
        .layoutWeight(1)
        .padding({ left: 14, right: 14, top: 10 })
        .scrollBar(BarState.Off)
      }

      if (this.selected.length > 0) {
        Row() {
          Text('已选 ' + this.selected.length + ' 道')
            .fontSize(13)
            .fontColor(Palette.sub)
          Blank()
          Button('取消')
            .fontSize(13)
            .height(34)
            .backgroundColor('#F1F0EC')
            .fontColor(Palette.text)
            .onClick(() => {
              this.selected = [];
            })
          Button(this.busy ? this.busyText : 'AI 解析')
            .fontSize(13)
            .height(34)
            .enabled(!this.busy)
            .backgroundColor('#E6F2F0')
            .fontColor(Palette.primary)
            .margin({ left: 8 })
            .onClick(() => {
              this.parseSelected();
            })
          Button('组卷')
            .fontSize(13)
            .height(34)
            .backgroundColor(Palette.primary)
            .fontColor('#FFFFFF')
            .margin({ left: 8 })
            .onClick(() => {
              this.makePaper();
            })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor('#FFFFFF')
        .border({ width: { top: 1 }, color: Palette.border })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
