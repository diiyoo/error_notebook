# 错题本 · 纯本地鸿蒙版

一个**不需要 NAS、不需要服务器、不需要账号**的错题本。所有数据只存在这台手机上。

和仓库里另一个 `harmony/` 的区别：

| | `harmony/`（NAS 壳） | `harmony-local/`（这个） |
|---|---|---|
| 形态 | ArkWeb 壳，加载 NAS 网页 | 原生 ArkUI 页面 |
| 数据在哪 | NAS 的 SQLite | 手机本地的关系型数据库 |
| 需要 NAS 吗 | 必须 | **不需要** |
| 多设备同步 | 有（同一个 NAS） | 没有（各存各的） |
| AI 解析 | 走 NAS 转发 | 手机直连你填的 API |
| 适合谁 | 家里有常开的 NAS | 只有手机、或不想折腾服务器 |

---

## 一、跑起来

### 需要

- DevEco Studio（含 HarmonyOS SDK，API 版本与 `build-profile.json5` 里的 `compatibleSdkVersion: 26.0.0` 一致）
- 华为账号（只为自动签名）

### 步骤

1. DevEco Studio 打开**本目录**（`harmony-local/`，不是仓库根目录）
2. `File → Project Structure → Signing Configs`，勾选 **Automatically generate signature**
   - 签名信息会写进 `build-profile.json5` 的 `signingConfigs`（仓库里是空的，别把自己机器上的提交上来）
3. 手机开开发者模式 + USB 调试，连上电脑
4. 点 **Run**

首启会建库、建照片目录，不需要联网。

---

## 二、接上 AI（可选）

不配也能用：拍题、错题本、组卷、导出都正常，只有「AI 解析」和「识题」不可用。

在 **我的 → AI 解析** 里填：

| 字段 | 说明 |
|---|---|
| 接口地址 | OpenAI 兼容的 base，例如 `https://api.deepseek.com/v1`（填到 `/v1` 即可，代码会自己接 `/chat/completions`） |
| API Key | 你自己的 key，保存在应用私有 preferences 里 |
| 文本模型 | 例如 `deepseek-chat` |
| 视觉模型 | 识题才需要；不填就只用手打题干 |

请求**从手机直接发给你填的地址**，不经过任何中间服务器，也不内置任何公共 key。

想让 AI 输出稳定，建议用支持严格 JSON 的模型；解析失败时 App 会把模型原文的前 200 字显示在提示里。

---

## 三、功能

| 页面 | 能做什么 |
|---|---|
| 错题本 | 列表、按科目筛、按题干/标签/答案搜；勾选多道 → 「AI 解析」批量解析、「组卷」出卷 |
| 拍题 | 系统相机拍照 / 相册选图 / 手打题干；「识别文字」把照片转成题干；选科目、加标签 |
| 试卷 | 试卷列表、按题号预览、切换看答案、导出空白卷 / 含答案卷 |
| 我的 | AI 配置、数据统计、导出备份（JSON 文件 + 复制到剪贴板）、清空数据 |

组卷规则和 NAS 版一致：勾中的题默认进原题；如果这道题解析出过变式，会**连变式一起进卷**（变式是快照，原题以后改了也不影响已出的卷子）。

---

## 四、数据存在哪

| 内容 | 位置 |
|---|---|
| 错题、试卷 | 应用私有目录下的 `cuoti.db`（关系型数据库 / SQLite） |
| 照片 | 应用私有目录 `files/photos/*.jpg` |
| AI 配置 | 应用私有 preferences |
| 导出的试卷、备份 | 应用私有目录 `files/exports/` |

**卸载应用 = 数据全没**（HarmonyOS 不保留应用沙箱）。要留档就定期「我的 → 导出备份」，
再用「复制备份到剪贴板」把 JSON 粘到备忘录 / 电脑上。

表结构（两行）：

```sql
mistakes(id, subject, tag, question, answer, steps, knowledge, similar, photoPath, createdAt, updatedAt)
papers  (id, title, items, createdAt)
```

`steps` / `knowledge` / `similar` / `items` 是 JSON 字符串，读的时候坏数据自动退回空数组，不会让整页崩掉。

---

## 五、目录

```
entry/src/main/ets/
├─ entryability/EntryAbility.ets   启动：先建库，再 loadContent
├─ model/Types.ets                 领域模型（Mistake / Paper / AiConfig / 科目表）
├─ data/Store.ets                  SQLite 读写、照片/导出目录、AI 配置、变更通知
├─ service/Ai.ets                  OpenAI 兼容的解析与识题
├─ service/Media.ets               拍照、相册、复制进沙箱、转 base64
├─ service/Paper.ets               组卷、A4 HTML、备份导出
├─ common/Theme.ets                配色与小工具
└─ pages/                          Index（四个 Tab）/ Detail / PaperView
```

---

## 六、已知限制

- **没有打印**：v1 只导出 A4 排版的 HTML，能否打印取决于你用什么打开它。接 HarmonyOS 打印（PrintKit）是下一步。
- **没有同步**：两台手机之间不互通，换机只能靠备份 JSON（目前是导出，还没有导入解析器）。
- **导出在应用沙箱里**：所以额外提供了「复制到剪贴板」。用系统文件选择器存到公共目录是下一步。
- **识题依赖视觉模型**：没配视觉模型时，只能手打题干。
- **没有编辑功能**：错题只能删了重加（解析可以重跑）。
