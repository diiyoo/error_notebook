import { promptAction } from '@kit.ArkUI';
import { AiConfig } from '../model/Types';
import { Store } from '../data/Store';
import { Palette } from '../common/Theme';
import { backupText, exportBackup } from '../service/Paper';
import { pasteboard } from '@kit.BasicServicesKit';

/** 我的：AI 通道配置、数据备份、清空、关于。 */
@Component
export struct SettingsPage {
  @State baseUrl: string = '';
  @State apiKey: string = '';
  @State chatModel: string = '';
  @State visionModel: string = '';
  @State mistakes: number = 0;
  @State papers: number = 0;
  @State photos: number = 0;
  private off: () => void = () => {
  };

  aboutToAppear(): void {
    this.loadConfig();
    this.stats();
    this.off = Store.instance.onChange(() => this.stats());
  }

  aboutToDisappear(): void {
    this.off();
  }

  private async loadConfig(): Promise<void> {
    const cfg: AiConfig = await Store.instance.loadAiConfig();
    this.baseUrl = cfg.baseUrl;
    this.apiKey = cfg.apiKey;
    this.chatModel = cfg.chatModel;
    this.visionModel = cfg.visionModel;
  }

  private stats(): void {
    this.mistakes = Store.instance.mistakes.length;
    this.papers = Store.instance.papers.length;
    let n: number = 0;
    for (const m of Store.instance.mistakes) {
      if (m.photoPath) {
        n++;
      }
    }
    this.photos = n;
  }

  private async saveConfig(): Promise<void> {
    const cfg: AiConfig = {
      baseUrl: this.baseUrl,
      apiKey: this.apiKey,
      chatModel: this.chatModel,
      visionModel: this.visionModel
    };
    await Store.instance.saveAiConfig(cfg);
    promptAction.showToast({ message: '已保存' });
  }

  private doExport(): void {
    try {
      const path = exportBackup();
      promptAction.showToast({ message: '已导出到：' + path, duration: 5000 });
    } catch (e) {
      promptAction.showToast({ message: '导出失败：' + (e as Error).message });
    }
  }

  private async copyBackup(): Promise<void> {
    try {
      const text = backupText();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      promptAction.showToast({ message: '备份已复制到剪贴板（' + Math.round(text.length / 1024) + ' KB），可粘贴到备忘录或电脑' , duration: 5000 });
    } catch (e) {
      promptAction.showToast({ message: '复制失败：' + (e as Error).message });
    }
  }

  private confirmClear(): void {
    AlertDialog.show({
      title: '清空全部数据',
      message: '错题、试卷和照片都会被删除，且不可恢复。建议先导出备份。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: Palette.danger,
        action: () => {
          this.clearAll();
        }
      }
    });
  }

  private async clearAll(): Promise<void> {
    const ids: string[] = [];
    for (const m of Store.instance.mistakes) {
      ids.push(m.id);
    }
    for (const id of ids) {
      await Store.instance.removeMistake(id);
    }
    const pids: string[] = [];
    for (const p of Store.instance.papers) {
      pids.push(p.id);
    }
    for (const pid of pids) {
      await Store.instance.removePaper(pid);
    }
    promptAction.showToast({ message: '已清空' });
  }

  @Builder
  private fieldLabel(text: string) {
    Text(text)
      .fontSize(12)
      .fontColor(Palette.sub)
      .width('100%')
      .margin({ top: 14, bottom: 6 })
  }

  build() {
    Scroll() {
      Column() {
        // AI 配置
        Column() {
          Text('AI 解析')
            .fontSize(15)
            .fontColor(Palette.text)
            .width('100%')
          Text('填你自己的 OpenAI 兼容接口。不填也能用，只是「AI 解析 / 识题」不可用。请求直接从手机发出，不经过任何中间服务器。')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 6 })

          this.fieldLabel('接口地址（base）')
          TextInput({ placeholder: 'https://api.deepseek.com/v1', text: this.baseUrl })
            .height(42)
            .fontSize(13)
            .backgroundColor(Palette.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this.baseUrl = v;
            })

          this.fieldLabel('API Key')
          TextInput({ placeholder: 'sk-…', text: this.apiKey })
            .height(42)
            .fontSize(13)
            .type(InputType.Password)
            .backgroundColor(Palette.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this.apiKey = v;
            })

          this.fieldLabel('文本模型')
          TextInput({ placeholder: 'deepseek-chat', text: this.chatModel })
            .height(42)
            .fontSize(13)
            .backgroundColor(Palette.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this.chatModel = v;
            })

          this.fieldLabel('视觉模型（识题用，可空）')
          TextInput({ placeholder: '留空则不能识题', text: this.visionModel })
            .height(42)
            .fontSize(13)
            .backgroundColor(Palette.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this.visionModel = v;
            })

          Button('保存配置')
            .width('100%')
            .height(44)
            .margin({ top: 18 })
            .backgroundColor(Palette.primary)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.saveConfig();
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(Palette.card)
        .borderRadius(14)
        .border({ width: 1, color: Palette.border })

        // 数据
        Column() {
          Text('数据')
            .fontSize(15)
            .fontColor(Palette.text)
            .width('100%')
          Text('错题 ' + this.mistakes + ' 道 · 试卷 ' + this.papers + ' 张 · 带照片 ' + this.photos + ' 道')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 6 })

          Button('导出备份（JSON）')
            .width('100%')
            .height(42)
            .margin({ top: 14 })
            .backgroundColor('#E6F2F0')
            .fontColor(Palette.primary)
            .onClick(() => {
              this.doExport();
            })

          Button('复制备份到剪贴板')
            .width('100%')
            .height(42)
            .margin({ top: 10 })
            .backgroundColor('#F1F0EC')
            .fontColor(Palette.text)
            .onClick(() => {
              this.copyBackup();
            })

          Button('清空全部数据')
            .width('100%')
            .height(42)
            .margin({ top: 10 })
            .backgroundColor('#FDF2F2')
            .fontColor(Palette.danger)
            .onClick(() => {
              this.confirmClear();
            })
        }
        .width('100%')
        .padding(16)
        .margin({ top: 12 })
        .backgroundColor(Palette.card)
        .borderRadius(14)
        .border({ width: 1, color: Palette.border })

        // 关于
        Column() {
          Text('关于')
            .fontSize(15)
            .fontColor(Palette.text)
            .width('100%')
          Text('错题本 1.0 · 纯本地版')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 6 })
          Text('所有数据只存在这台手机上：错题与试卷在应用私有数据库里，照片在应用沙箱目录。' +
            '卸载应用会一起删除，请定期导出备份。')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .margin({ top: 6 })
        }
        .width('100%')
        .padding(16)
        .margin({ top: 12, bottom: 24 })
        .backgroundColor(Palette.card)
        .borderRadius(14)
        .border({ width: 1, color: Palette.border })
      }
      .padding({ left: 14, right: 14, top: 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
    .scrollBar(BarState.Off)
  }
}
