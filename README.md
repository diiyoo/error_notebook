# 错题训练 · 自托管版 + 鸿蒙手机壳

拍题收集错题 → AI 分步解析 → 自动归类 → 一键组卷 → A4 打印。

**数据和照片全部存在你自己的机器上**，浏览器只留一份缓存；手机、平板、电脑打开同一个地址就是同一份数据。
`harmony/` 是一个鸿蒙 ArkWeb 壳，装到手机上就是个 App，内部还是这个网页。

---

## 目录结构

```
error_notebook/
├─ server.py            后端：静态页 + SQLite + 照片文件 + AI 转发（Python 标准库，零第三方依赖）
├─ web/                 前端：index.html + css/ + js/，一套 DOM 自适应三端
├─ Dockerfile
├─ docker-compose.yml
├─ verify-nas.js        端到端验证脚本（36 项）
├─ verify-var.js        变式组卷验证脚本（42 项）
├─ harmony/             鸿蒙 ArkWeb 壳（用 DevEco Studio 打开）
│  ├─ entry/src/main/ets/pages/Index.ets   ← NAS_URL 在这里改
│  └─ README.md                            壳的构建 / 签名说明
├─ harmony-local/       纯本地鸿蒙版：同一套 web/ 装进 ArkWeb 壳，数据存手机本地
│  └─ README.md                            构建、AI 配置、数据位置
└─ LICENSE              PolyForm Noncommercial License 1.0.0
```

运行时数据（`data/`、`cuoti.db`、照片）**不入库**，见 `.gitignore`。

## 两个版本怎么选

| | 本目录的 NAS 版 + `harmony/` 壳 | `harmony-local/` |
|---|---|---|
| 需要 NAS | 需要 | **不需要** |
| 数据在哪 | 你的服务器 | 手机本地（IndexedDB） |
| 多设备同一份数据 | 有 | 没有 |
| 适合 | 家里有常开 NAS、想手机电脑共用 | 只有手机、不想折腾服务器 |

两边**界面完全一致**——纯本地版就是把 `web/` 原样打进 App，把数据层换成本机 IndexedDB，
AI 由用户自填 OpenAI 兼容接口。下面主要讲 NAS 版；纯本地版见
[`harmony-local/README.md`](harmony-local/README.md)。

---

# 一、新用户：从零跑起来

## 0. 你需要什么

| 项 | 说明 |
|---|---|
| 一台常开的机器 | NAS（群晖 / 威联通 / 任意 Linux）最省事；也可以是家里一台旧电脑，Windows 或 macOS 都行 |
| Docker | NAS 上装 Container Manager / Docker；不想用 Docker 的话，有 Python 3.8+ 也能直接跑 |
| 局域网 | 手机和这台机器连同一个 Wi-Fi |
| AI 通道（可选） | 不接也能用：录入、错题本、组卷、打印都正常，只有「AI 解析 / 识题」不可用 |

## 1. 把代码放到机器上

```bash
git clone https://github.com/<你的账号>/error_notebook.git
# 或者直接把仓库下载成 zip 解压
```

放到 NAS 上的话，一般是 `/volume1/docker/error_notebook`（群晖）这类路径。

## 2. 启动

**方式 A：Docker（推荐）**

```bash
cd error_notebook
docker compose up -d --build      # 群晖在 Container Manager → 项目 → 新增，选 docker-compose.yml
```

**方式 B：不用 Docker，直接跑 Python**

```bash
cd error_notebook
python3 server.py                 # 默认监听 8099
# 后台常驻
nohup python3 server.py > cuoti.log 2>&1 &
```

## 3. 确认起来了

```bash
curl http://127.0.0.1:8099/api/health
```

正常会返回类似：

```json
{"ok": true, "db": true, "data_dir": "...", "photos": 0, "build": "2026-12-13.1",
 "ai": false, "web_ok": true, "web_problems": []}
```

- `web_ok: true` = 前端文件是同一批，没缺文件
- `ai: false` = 还没配 AI 通道（不影响基础功能，见下面第四节）

## 4. 打开用

- 电脑：`http://<NAS 的 IP>:8099`
- 手机：连同一个 Wi-Fi，同样的地址打开；Safari「分享 → 添加到主屏幕」、Chrome「菜单 → 添加到主屏幕」，之后就全屏无地址栏，跟 App 一样

> 不知道 NAS 的 IP？群晖在「控制面板 → 信息中心 → 网络」看，或者路由器后台的客户端列表里找。

---

# 二、部署到 NAS（群晖 DSM 7.x · Container Manager）

1. 把整个仓库拷到 NAS，例如 `/volume1/docker/error_notebook`
2. 打开 **Container Manager → 项目 → 新增**
   - 项目名称：`cuoti-nas`
   - 路径：选 `/volume1/docker/error_notebook`
   - 来源：**使用现有的 docker-compose.yml**
3. 一路「下一步 → 完成」。首次会构建镜像（约 1–2 分钟，镜像 ~60MB）
4. 浏览器打开 `http://NAS的IP:8099`

`docker-compose.yml` 里两个挂载别动：

```yaml
volumes:
  - ./data:/data        # 错题数据与照片，备份就备份这个目录
  - ./web:/app/web      # 前端挂进容器，改页面不用重建镜像
```

不装 Docker 的机器，套件中心装 **Python3**，SSH 登录后 `python3 server.py` 即可；想开机自启，在「控制面板 → 任务计划」加一条开机触发的自定义脚本。Windows 上也可以直接 `python server.py`，双击一个 bat 也行。

---

# 三、配置项一览

全部走环境变量，没有配置文件。

| 变量 | 默认 | 作用 |
|---|---|---|
| `PORT` | `8099` | 监听端口 |
| `DATA_DIR` | `./data` | 数据目录（SQLite + 照片都在里面） |
| `WEB_DIR` | `./web` | 前端目录 |
| `PLATFORM_BASE` | 空 | AI 网关地址，例如 `https://ai.example.com` |
| `WB_APP_KEY` | 空 | AI 网关签发的应用 key |

改端口就改 `docker-compose.yml` 的 `ports: "8099:8099"`，左边是 NAS 对外端口。

---

# 四、接上 AI（可选）

浏览器**不能**直连 AI 平台：平台按 Origin 精确校验，局域网 IP 会在 CORS 预检阶段被拦掉（已实测）。

所以链路是：

```
手机/电脑浏览器  →  你的服务器 /api/ai  →  你配置的 AI 网关
                    （服务端带上 x-wb-webapp-access-key，不受同源限制）
```

配法：在 `docker-compose.yml` 的 `environment` 里取消注释并填上自己的值，然后重启容器。

```yaml
environment:
  PORT: "8099"
  DATA_DIR: /data
  PLATFORM_BASE: https://your-ai-gateway.example.com
  WB_APP_KEY: your-app-key
```

填好后 `curl http://127.0.0.1:8099/api/health` 里的 `ai` 会变成 `true`。
没配也能用，只是点「AI 解析」会明确告诉你「未配置 AI 通道」。

---

# 五、鸿蒙端怎么连到 NAS

`harmony/` 只是一个壳：界面、数据、AI 全在 NAS 上，壳负责显示 + 拍照/选图。所以**先把 NAS 跑起来、拿到它的局域网 IP**，再来配这一端。

## 1. 改 NAS 地址（必做）

打开 `harmony/entry/src/main/ets/pages/Index.ets`，第一行常量：

```ts
// 改成你自己 NAS 的局域网地址，末尾斜杠别丢
const NAS_URL: string = 'http://192.168.1.100:8099/';
```

- 必须是**局域网 IP**（`192.168.x.x` / `10.x.x.x` / `172.16~31.x.x`），不要写 `127.0.0.1` 或 `localhost`（那是手机自己）
- 写成 NAS 的实际 IP + 你在第三节里定的端口
- 手机和 NAS 要在同一个网段；如果 NAS 走的是路由器下的二级网络，先确认手机能直接用浏览器打开这个地址

## 2. 改包名（建议）

`harmony/AppScope/app.json5`：

```json5
"bundleName": "com.example.cuoti",   // 换成你自己的，例如 com.yourname.cuoti
"vendor": "example",
```

包名决定了手机上装的是不是同一个应用：改包名 = 装成一个新 App，不会覆盖旧的。

## 3. 打开工程并签名

1. 用 **DevEco Studio** 打开 `harmony/` 目录
2. `File → Project Structure → Signing Configs`，勾选 **Automatically generate signature**（需要登录华为账号）
3. 签名信息会写进 `harmony/build-profile.json5` 的 `signingConfigs`，里面是本机路径和凭据，**不要提交到仓库**（这个文件的 `signingConfigs` 在仓库里是空的，就是为了这个）

## 4. 构建 / 安装

- DevEco 里点 **Run** 直接装到已连接的手机；或 `Build → Build Hap(s)` 出包再用 hdc 安装
- 手机需要开启「开发者模式 + USB 调试」，并在弹窗里允许安装

## 5. 壳里已经处理好的事

| 行为 | 实现 |
|---|---|
| 拍照 / 选图 | 网页里的 `<input type=file>` 触发 `onShowFileSelector`，弹「拍照 / 从相册选」，选完把 URI 交给网页 |
| 网络 | 启动时 `NetEnv.ensureWifiBound()` 把应用绑到 `192.168.x.x` 的 Wi-Fi，避免手机同时开移动数据时走蜂窝网导致连不上 NAS |
| 返回键 | 网页能后退就后退；在首页不会误触退出 |

## 6. 装好后白屏 / 连不上，按这个顺序查

1. 手机浏览器直接打开 `http://<NAS-IP>:8099`，能开 → 说明网络没问题，是壳里的 `NAS_URL` 写错了
2. 浏览器也打不开 → 检查端口、防火墙、手机是否在同一 Wi-Fi（把移动数据关掉再试）
3. 壳里白屏但浏览器正常 → 重新确认 `Index.ets` 的 `NAS_URL` 末尾有没有 `/`，改完要**重新构建**才会生效
4. 拍照没反应 → 检查应用是否有相机 / 相册权限

---

# 六、组卷：原题和变式都能进卷

AI 解析时每道题会顺带生成 2 道同型变式（换数字、换情境，难度不变）。
**在错题本勾上题，卡片下面就会展开「进卷：原题 / 变式① / 变式②」，直接点就行。**

- 卡片右下角先看得到「2 道变式」，就知道这题有没有变式可换
- **只练原题** —— 默认状态，什么都不用点
- **原题 + 变式一起练** —— 再点「变式①」，操作条会显示「共 N 题」
- **原题做过了，只想练同型题** —— 点「变式①」把「原题」取消掉
- **这题这次不想练** —— 三个都取消，这题就跳过
- 选多了想批量改 —— 点「生成试卷」进弹窗，里面能「全部换变式 / 恢复原题」，
  弹窗和卡片是同一份选择，改哪边都算数

变式题会把题干和答案**存进试卷里**（快照）。好处是以后原题改了、删了，这份卷子
还是当初组的那一份，打印出来不会变。`papers` 表因此多了一个 `items` 列，老库启动时
自动补上，老试卷照旧能打开。

---

# 七、数据在哪、怎么备份

| 内容 | 位置 |
|---|---|
| 错题、解析、试卷 | `data/cuoti.db`（SQLite，WAL 模式） |
| 照片原图 | `data/photos/<题目id>.jpg` |

**备份 = 把整个 `data` 目录拷走。** 换机器或重建容器时把它放回原处即可，不用做任何导入操作。

建议在 NAS 上用 Hyper Backup 或快照把 `data` 目录纳入定期备份。

---

# 八、升级

`docker-compose.yml` 已经把 `./web` 挂进了容器（`- ./web:/app/web`），所以：

- **只改页面（HTML / CSS / JS）** → 把新文件覆盖到 `web/` 目录，浏览器 **Ctrl+F5 强刷** 就生效，不用重启容器、不用重建镜像
- **改了 `server.py`** → 需要重启容器（Container Manager 里「停止 → 启动」）
- 改了 `Dockerfile` / 依赖 → 才需要「重新构建」

> 如果容器是早先建的、`docker-compose.yml` 里没有 `- ./web:/app/web` 这一行，
> 容器里跑的是构建时打进去的那份副本，**改了文件也不会生效**。
> 这种情况下必须重新构建一次（项目 → 构建），之后才会有热更新。

## ⚠️ 升级一律「整个 web 目录覆盖」，不要挑文件

这个项目的前端是一堆互相配合的 JS，不是一个个独立插件。
曾经出现过：只换了 `books.js`（列表上多了「变式」选择），没换 `store.js`（还认旧接口），
结果**变式能选、点了「生成试卷」却什么也没有，也不报错**——因为旧 `createPaper`
收到不认识的参数就返回空，弹窗照样关掉。

| 改了什么 | 要覆盖什么 |
|---|---|
| 任何前端改动 | **整个 `web/` 目录** |
| 后端改动 | `server.py`（并重启容器） |
| 两者都改 | 上面两样一起，按需重建一次 |

## 升级后怎么确认真的生效了

打开「我的」页，右下角有 **程序自检** 卡片：

```
程序自检                                   通过
构建 2026-12-13.1
数据目录 /data
前端文件：与后端同一批
[ 重新检测 ]
```

- 显示 **通过** = 前后端是同一批文件
- 显示 **N 处待修** = 有文件没覆盖到，下面会直接点名，例如
  `js/store.js：createPaper 还不认试卷条目（旧版）`
- 页面顶部同时会挂一条红条，点「怎么修」给步骤

服务端启动时也会体检一次，控制台会打印「前端文件体检：通过 / 未通过」。

---

# 九、自检脚本

```bash
npm i -D playwright            # 或用已有的 playwright 环境
node verify-nas.js             # 默认打 http://127.0.0.1:8099/
node verify-var.js             # 组卷掺变式（42 项）

# 打别的地址
NAS_URL=http://<NAS-IP>:8099/ node verify-nas.js
# 拍照用例需要一张本地题目照片
PHOTO=/path/to/photo.jpg NAS_URL=http://<NAS-IP>:8099/ node verify-nas.js
```

`verify-nas.js` 覆盖 36 项：建库、拍照识题、写库、照片落盘与回读、第二台设备自动拉取、
双向改动同步、AI 解析、组卷、删除同步（含照片清理）、刷新持久化、三端断点布局、设置页。

`verify-var.js` 覆盖 42 项：列表里选原题/变式、弹窗与卡片互同步、生成后的卷子内容、
落库结构、第二台设备、删原题后变式仍在、老试卷兼容。

---

# 十、排错

| 现象 | 先查什么 |
|---|---|
| `http://NAS-IP:8099` 打不开 | 容器/进程是否在跑（`docker ps`）、端口是否被防火墙拦、是否同网段 |
| 页面能开但一片空白 | 打开「我的 → 程序自检」，看是不是前端文件不全；再看浏览器控制台报错 |
| AI 解析报「未配置 AI 通道」 | 没设 `PLATFORM_BASE` / `WB_APP_KEY`，或设了没重启 |
| AI 解析 401 / 403 | key 不对，或该网关不认这个 Origin（服务端转发不该有 Origin 问题，先看 key） |
| 照片上传失败 | `data/photos` 目录是否可写；容器里 `/data` 挂载是否生效 |
| 手机上拍照按钮没反应 | 是否 https 之外的 http：`<input capture>` 内网可用；若用了自签 https 需信任证书 |
| 升级后功能"看着有、点了没用" | 前端没整目录覆盖，跑一次「程序自检」看哪几个文件旧了 |

---

# 十一、已知边界（先说清楚，免得误会）

- **只适合内网**。没有账号体系，谁能连上 8099 谁就能读写全部数据。要外网访问请自己加 HTTPS 反代 + 访问控制，别把端口直接映射到公网。
- **单用户**。没有多账号隔离，一家人共用一份数据。
- **照片不做回收站**。删题即删文件。
- **鸿蒙壳只是壳**。所有逻辑和 AI 都在服务端，NAS 不通壳里就是一片空白。
- **数据库是 SQLite 单文件**。够一个家庭用，不是给多人并发设计的。

---

# License

**PolyForm Noncommercial License 1.0.0** — 仅限非商业用途，全文见 [LICENSE](LICENSE)。

| | |
|---|---|
| ✅ 可以 | 自己用、家里用、随便改、送给别人一起用、教学 / 研究 / 公益组织使用 |
| ❌ 不可以 | 任何商业用途：拿去卖、打包进付费产品、装到公司业务系统里 |
