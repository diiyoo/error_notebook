# 错题训练 · 鸿蒙手机版（ArkWeb 壳）

一个极薄的壳：加载 NAS 上的错题训练网页，手机只负责显示、拍照 / 选图。**界面和数据都在 NAS 上**，这个工程里没有业务逻辑。

## 先决条件

1. NAS 上的错题训练已经跑起来，手机浏览器能打开 `http://<NAS-IP>:8099`
2. 装了 DevEco Studio（含 HarmonyOS SDK）

## 一、改 NAS 地址（必做）

`entry/src/main/ets/pages/Index.ets`：

```ts
// 改成你自己 NAS 的局域网地址，末尾斜杠别丢
const NAS_URL: string = 'http://192.168.1.100:8099/';
```

要点：

- 用**局域网 IP**（`192.168.x.x` / `10.x.x.x` / `172.16~31.x.x`），不能写 `127.0.0.1` 或 `localhost`——那指的是手机自己
- 手机和 NAS 必须同网段；先用手机浏览器验证这个地址能打开，再改壳
- 改了要**重新构建**才生效

## 二、改包名（建议）

`AppScope/app.json5`：

```json5
"bundleName": "com.example.cuoti",   // 换成你自己的
"vendor": "example",
```

包名不同 = 手机上装成另一个 App，不会覆盖已有的那个。发布前务必换成你自己的域名倒写。

## 三、构建 / 签名

1. 用 DevEco Studio 打开本目录（`harmony/`）
2. `File → Project Structure → Signing Configs`，勾选 **Automatically generate signature**（需登录华为账号）
3. Run，或 `Build → Build Hap(s)` 出包后用 hdc 安装

> 仓库里的 `build-profile.json5` 的 `signingConfigs` 是空的，这是有意为之：
> 签名配置里是本机证书路径和加密凭据，不能被提交。请在自己机器上生成。

## 四、壳做了什么

| 行为 | 实现 |
|---|---|
| 拍照 / 选图 | 网页里的 `<input type=file>` 触发 `onShowFileSelector`，弹「拍照 / 从相册选」，选完把 URI 交给网页 |
| 网络绑定 | 启动时 `NetEnv.ensureWifiBound()` 把应用绑到 `192.168.x.x` 的 Wi-Fi，避免手机同时开移动数据时默认走蜂窝网、连不到 NAS |
| 返回键 | 网页能后退就后退；在首页不会误触退出 |

## 五、装好后白屏？

1. 手机浏览器直接访问 `http://<NAS-IP>:8099`，能开 → 壳里的 `NAS_URL` 写错了
2. 浏览器也打不开 → 端口被防火墙拦、或手机不在同一 Wi-Fi
3. 地址对、浏览器能开、壳里仍白屏 → 检查末尾 `/`，并确认改完重新构建过
4. 拍照没反应 → 检查相机 / 相册权限

## 六、目录

```
AppScope/                     应用级配置（bundleName、图标、版本）
entry/src/main/ets/pages/     Index.ets —— 壳的主页面，NAS_URL 在这里
entry/src/main/ets/common/    NetEnv.ets —— Wi-Fi 绑定
entry/src/main/resources/     图标、字符串、网络配置
build-profile.json5           构建配置（签名请自己生成）
```
