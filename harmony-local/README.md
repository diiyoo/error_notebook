# 错题训练 · 纯本机版（鸿蒙）

和 NAS 版**同一套界面**：`web/` 的 index.html + css + js 原样打包进 `rawfile/web`，
外面套一个 ArkWeb 壳。**唯一的区别是数据存在哪**：

| | NAS 版 | 这个（本机版） |
|---|---|---|
| 界面 / 页面 / 交互 / 逻辑 | `web/` | 同一份 `web/`（只删了 NAS 相关文案） |
| 数据 | 服务器上的 SQLite | 这台手机上的 IndexedDB（同一份 `db.js`） |
| 同步 | 有 | 没有（只有这一台设备） |
| AI | NAS 转发 | 用户自己填 OpenAI 兼容接口，App 内直连 |

## 对 `web/` 的改动（只有 5 个文件）

| 文件 | 改了什么 |
|---|---|
| `js/cloud.js` | **整个换成「本机数据通道」**：`auth` 给一个固定本机身份；`db` 只是占位（本机版不调）；`llm` 改成走用户填的 OpenAI 兼容接口（原生桥 `cuotiNative.post`，没有 CORS 问题） |
| `js/store.js` | `sync()` 开头加一行 `if (C.localOnly) return;` —— 本机版没有云端可同步 |
| `js/app.js` | 顶栏 / 侧栏文案 NAS → 本机；「NAS 存储」弹窗换成「本机存储」；新增「AI 接口设置」弹窗 |
| `js/views/settings.js` | 「立即同步到 NAS」那一行换成「AI 接口设置」；「NAS 连接信息」→「本机存储」；「清空本机缓存」→「清空全部数据」；存储说明文字 |
| `index.html` | 三处默认文案（NAS 本机 / 数据存在 NAS 上 / NAS 存储）→ 本机 |

其余页面（首页 / 拍题 / 错题本 / AI 解析 / 试卷 / 我的 的布局、样式、交互、数据逻辑）**完全没动**。

## 跑起来

DevEco Studio 打开 `harmony-local/` → `File → Project Structure → Signing Configs` 勾自动签名 → Run。

- bundle：`com.example.cuoti.local`（和 NAS 壳 `com.example.cuoti` 并存，互不影响）
- 首次打开为空白数据；不需要联网，不需要 NAS

## 数据

- 存在 WebView 的 IndexedDB：库名 `cuoti-v2`，store 沿用 `db.js` 的 `mistakes` / `papers` / `photos` / `meta`
- 只在这台手机的这个 App 里；**卸载即丢**。用「我的 → 导出数据」导出 JSON 备份
- AI 接口配置存在 localStorage：`cuoti.ai.config`

## AI 接口

「我的 → AI 接口设置」填四项：接口地址（OpenAI 兼容 base，如 `https://api.deepseek.com/v1`）、
API Key、文本模型、视觉模型（识题用，可空）。

- 请求由页面发到 `window.cuotiNative.post`（`Index.ets` 里的 `CuotiBridge`，用 `@kit.NetworkKit` 的 http）
  —— 走原生，不受 WebView CORS 限制
- 没配也能用：错题本、组卷、打印照旧；只有 AI 解析 / 识题会提示去配置
- 非流式：一次拿到完整结果，再显示

## 目录

```
harmony-local/
├─ entry/src/main/ets/pages/Index.ets        ArkWeb 壳 + 照片选择 + 原生网络桥 CuotiBridge
├─ entry/src/main/ets/entryability/EntryAbility.ets   setWebDebuggingAccess 打开，方便 CDP 调试
├─ entry/src/main/resources/rawfile/web/     web/ 的拷贝（上面 5 个文件做了本机化改动）
└─ README.md
```

> `rawfile/web` 是 `web/` 的**拷贝**。以后 `web/` 改了，要重新拷一遍并重新打上这 5 个文件的改动
> （对照上表和 git 历史里的 `js/cloud.js`）。
