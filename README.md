# 错题训练 · 自托管版 + 鸿蒙手机壳

拍题收集错题 → AI 分步解析 → 自动归类 → 一键组卷 → A4 打印。

**数据和照片全部存在你自己的 NAS 上**，浏览器只留一份缓存；手机、平板、电脑打开同一个地址就是同一份数据。
手机端另有一个鸿蒙 ArkWeb 壳（`harmony/`），装到手机上就是个 App，内部还是这个网页。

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
│  ├─ entry/src/main/ets/pages/Index.ets   NAS_URL 就是它加载的地址
│  └─ README.md                            壳的构建 / 签名说明
└─ LICENSE              PolyForm Noncommercial License 1.0.0
```

运行时数据（`data/`、`cuoti.db`、照片）**不入库**，见 `.gitignore`。

---

## 组卷：原题和变式都能进卷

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

## 一、部署到 NAS（群晖 DSM 7.x · Container Manager）

1. 把整个仓库拷到 NAS，例如 `/volume1/docker/cuoti-nas`
2. 打开 **Container Manager → 项目 → 新增**
   - 项目名称：`cuoti-nas`
   - 路径：选 `/volume1/docker/cuoti-nas`
   - 来源：**使用现有的 docker-compose.yml**
3. 一路「下一步 → 完成」。首次会构建镜像（约 1–2 分钟，镜像 ~60MB）
4. 浏览器打开 `http://NAS的IP:8099`

验证是否起来：`http://NAS的IP:8099/api/health` 应返回
`{"ok": true, "db": true, "data_dir": "/data", ...}`

### 另一种：不用 Docker

套件中心装 **Python3**，SSH 登录后：

```bash
cd /volume1/docker/cuoti-nas
python3 server.py          # 前台跑，Ctrl+C 停
# 或后台常驻
nohup python3 server.py > cuoti.log 2>&1 &
```

想开机自启，在「控制面板 → 任务计划」里加一条开机触发的自定义脚本，指向上面这条命令。

### 以后改前端 / 升级怎么生效

`docker-compose.yml` 已经把 `./web` 挂进了容器（`- ./web:/app/web`），所以：

- **只改页面（HTML / CSS / JS）** → 把新文件覆盖到 NAS 的 `web/` 目录，
  浏览器 **Ctrl+F5 强刷** 就生效，不用重启容器、不用重建镜像
- **改了 `server.py`** → 需要重启容器（Container Manager 里「停止 → 启动」）
- 改了 `Dockerfile` / 依赖 → 才需要「重新构建」

> 如果容器是早先建的、`docker-compose.yml` 里没有 `- ./web:/app/web` 这一行，
> 容器里跑的是构建时打进去的那份副本，**改了文件也不会生效**。
> 这种情况下必须重新构建一次（项目 → 构建），之后才会有热更新。

#### ⚠️ 升级一律「整个 web 目录覆盖」，不要挑文件

这个项目的前端是一堆互相配合的 JS，不是一个个独立插件。
曾经出现过：只换了 `books.js`（列表上多了「变式」选择），没换 `store.js`（还认旧接口），
结果**变式能选、点了「生成试卷」却什么也没有，也不报错**——因为旧 `createPaper`
收到不认识的参数就返回空，弹窗照样关掉。

| 改了什么 | 要覆盖什么 |
|---|---|
| 任何前端改动 | **整个 `web/` 目录** |
| 后端改动 | `server.py`（并重启容器） |
| 两者都改 | 上面两样一起，按需重建一次 |

#### 升级后怎么确认真的生效了

打开「我的」页，右下角有 **程序自检** 卡片：

```
程序自检                                   通过
构建 2026-10-23.3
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

## 二、装到手机上

### 直接加主屏幕（不用装壳）

手机连着家里同一个 Wi-Fi，浏览器打开 `http://192.168.x.x:8099`（就是 NAS 的局域网 IP）。

- **iPhone Safari**：分享 → 添加到主屏幕
- **安卓 Chrome**：右上角菜单 → 添加到主屏幕

加到主屏幕后是全屏无地址栏的，跟 App 差不多。手机端点「拍题」会直接调起相机。

### 用鸿蒙壳（`harmony/`）

`harmony/` 是一个 ArkWeb 壳：加载 NAS 上的网页，手机只负责显示、拍照/选图。

- 包名：`com.diiyoo.cuoti`
- 打开地址：`entry/src/main/ets/pages/Index.ets` 里的 `NAS_URL`（默认 `http://192.168.1.6:8099/`，**换成你自己的 NAS 地址**）
- 拍照：网页里的 `<input type=file>` 会触发 `onShowFileSelector`，弹出「拍照 / 从相册选」
- 网络：启动时 `NetEnv.ensureWifiBound()` 把应用绑到 192.168.x.x 的 Wi-Fi，避免走蜂窝网
- 返回：网页能后退就后退，在首页不会误触退出

构建：用 DevEco Studio 打开 `harmony/`，File → Project Structure → Signing Configs 勾选
**Automatically generate signature**（登录华为账号），然后 Run / Build HAP。
细节见 [`harmony/README.md`](harmony/README.md)。

---

## 三、数据在哪、怎么备份

| 内容 | 位置 |
|---|---|
| 错题、解析、试卷 | `data/cuoti.db`（SQLite，WAL 模式） |
| 照片原图 | `data/photos/<题目id>.jpg` |

**备份 = 把整个 `data` 目录拷走。** 换机器或重建容器时把它放回原处即可，不用做任何导入操作。

建议在 NAS 上用 Hyper Backup 或快照把 `data` 目录纳入定期备份。

---

## 四、端口

默认 `8099`。要改就改 `docker-compose.yml` 里这一行：

```yaml
ports:
  - "8099:8099"     # 左侧是 NAS 对外端口，改左边这个
```

改完在 Container Manager 里「重新构建」。同时确认「控制面板 → 安全性 → 防火墙」放行了该端口。

---

## 五、AI 解析为什么还能用

浏览器**不能**直连平台 AI：平台只放行它自己的发布域名，局域网 IP 会在 CORS 预检阶段被拦掉（已实测）。

所以链路是：

```
手机/电脑浏览器  →  NAS:8099/api/ai  →  平台 AI 通道
                    （服务端带 x-wb-webapp-access-key，不受同源限制）
```

- 解析：`deepseek-v4.1-flash`
- 识题：`hy3`（0 积分），失败自动切 `glm-5.3-flash`
- 换一个应用通道：改 `docker-compose.yml` 里的 `PLATFORM_BASE` / `WB_APP_KEY`

实测速度（局域网，本机 docker 外）：

| 动作 | 耗时 |
|---|---|
| 单题识题 | 1.6 s |
| 整页 4 题识别 | 3.5 s |
| 单题 AI 解析（分步+答案+知识点+2 道相似题） | 3.3 s（流式） |

---

## 六、自检

### 先看界面里的

「我的」→ **程序自检** 卡片：构建号、数据目录、前端文件是否与后端同一批。
旁边有「重新检测」。页面顶部出现红条，说明有文件没覆盖到。

服务端也能直接查：

```bash
curl http://NAS的IP:8099/api/health
# {"ok":true,"db":true,"build":"2026-10-23.3","web_ok":true,"web_problems":[],...}
```

### 再跑端到端

```bash
npm i -D playwright            # 或用已有的 playwright 环境
node verify-nas.js             # 默认打 http://127.0.0.1:8099/
node verify-var.js             # 组卷掺变式（42 项）
NAS_URL=http://192.168.1.6:8099/ node verify-nas.js
```

`verify-nas.js` 覆盖 36 项：建库、拍照识题、写库、照片落盘与回读、第二台设备自动拉取、
双向改动同步、AI 解析、组卷、删除同步（含照片清理）、刷新持久化、三端断点布局、设置页。

`verify-var.js` 覆盖 42 项：列表里选原题/变式、弹窗与卡片互同步、生成后的卷子内容、
落库结构、第二台设备、删原题后变式仍在、老试卷兼容。

---

## 七、已知边界（先说清楚，免得误会）

- **只适合内网**。没有账号体系，谁能连上 8099 谁就能读写全部数据。要外网访问请自己加 HTTPS 反代 + 访问控制，别把端口直接映射到公网。
- **单用户**。没有多账号隔离，一家人共用一份数据。
- **照片不做回收站**。删题即删文件。
- **升级方式**：替换 `server.py` 和 `web/` 后重启容器；`data/` 不要动，数据不受影响。
- **鸿蒙壳只是壳**。所有逻辑和 AI 都在 NAS 上，NAS 不通壳里就是一片空白。

---

## 版本说明

本仓库早先是「云端纯静态版」（只有前端，靠托管后端做登录 / 同步 / AI）。
2026-12 起改为现在的形态：**NAS 自托管版（`server.py` + `web/`）+ 鸿蒙手机壳（`harmony/`）**。
旧版本仍保留在 git 历史里，打 tag `pre-cuoti-import` 的位置就是替换前的最后一次提交。

---

## License

**PolyForm Noncommercial License 1.0.0** — 仅限非商业用途，全文见 [LICENSE](LICENSE)。

| | |
|---|---|
| ✅ 可以 | 自己用、家里用、随便改、送给别人一起用、教学 / 研究 / 公益组织使用 |
| ❌ 不可以 | 任何商业用途：拿去卖、打包进付费产品、装到公司业务系统里 |
