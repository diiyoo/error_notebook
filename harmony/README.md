# 错题训练 · 鸿蒙手机版

一个 ArkWeb 壳：加载 NAS 上的错题训练网页，手机只负责显示、拍照/选图，数据仍在 NAS 上。

- 包名：`com.diiyoo.cuoti`（独立包名，不覆盖任何现有应用）
- 打开地址：`entry/src/main/ets/pages/Index.ets` 里的 `NAS_URL`（默认 `http://192.168.1.6:8099/`）
- 拍照：网页里的 `<input type=file>` 会触发 `onShowFileSelector`，弹出「拍照 / 从相册选」，选完把 URI 交给网页
- 网络：启动时 `NetEnv.ensureWifiBound()` 把应用绑到带 192.168.x.x 的 Wi-Fi，避免走蜂窝网
- 返回：网页能后退就后退；在首页不会误触退出

## 构建 / 签名

1. 用 DevEco Studio 打开本目录
2. File → Project Structure → Signing Configs，勾选 **Automatically generate signature**（登录华为账号）
3. Run / Build HAP，安装到手机

当前 `entry-default-unsigned.hap` 是未签名包，只能用于检查产物；安装必须先在 DevEco 里自动签名，
或提供 `com.diiyoo.cuoti` 对应的签名 profile / p12 后由命令行签。
