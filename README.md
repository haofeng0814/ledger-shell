# 记账本原生壳（LedgerShell）— 免费自签版

这是给「记账本」网页版套的原生壳（iOS 17+）：**WKWebView 打开同一个云端记账本**，再增加一个快捷指令动作 **「识别账单」**：接收截图 → 打开记账本 → 自动识别 → 弹出结果卡片确认。彻底不经过 Safari、不需要粘贴确认。

- 没有 Mac / 没有苹果开发者账号也能装：用 **GitHub Actions 的免费 macOS 机器云端编译出未签名 IPA**，再在 Windows 上用 **Sideloadly** 拿你的普通 Apple ID 免费签名安装。
- 壳里打开的就是线上那份网页（后续网页更新，壳里自动是新的，无需重装）。

> GitHub Actions 用不了（比如账号建不了仓库）时，看同目录的 **BUILD-WITHOUT-GITHUB.md**：找一台 Mac 跑 `build_ipa.sh`，或租用云端 Mac 按小时按脚本打包。

---

## 一、云端编译 IPA（约 5 分钟，一次性）

1. 打开 https://github.com 注册/登录 → 右上角 **+ → New repository** → 名称填 `ledger-shell`，选 **Public**（公开仓库可用免费的 macOS 构建时长）→ **Create repository**。
2. 在这个新仓库页面点 **uploading an existing file**，把本目录（`native/ios/`）里的 `project.yml` 和 `LedgerShell` 文件夹整个拖进去 → **Commit changes**。
3. 再点 **Add file → Create new file**：
   - 文件名输入：`.github/workflows/build-ipa.yml`
   - 正文粘贴本目录 `.github/workflows/build-ipa.yml` 的全部内容 → **Commit changes**。
4. 点仓库顶部的 **Actions** → 首次会提示启用，点 **I understand my workflows, go ahead and enable them** → 点左侧 **build-ipa** → **Run workflow**（若提交时已自动在跑就等它跑完，约 3–6 分钟）。
5. 等它变绿 ✅ → 点进这次运行记录 → 页面底部 **Artifacts** → 下载 `LedgerShell-ipa.zip` → 解压得到 **`LedgerShell.ipa`**。
   - 变红 ❌ 就把报错日志（最后 40 行）发我，我改代码。

## 二、Windows 上免费自签安装

1. 电脑装两个东西：
   - **Sideloadly**：https://sideloadly.io （Windows 版）
   - **Apple Devices**（微软商店）或 **iTunes**（苹果官网 Windows 版），用来给 iPhone 提供驱动。
2. iPhone 用数据线连电脑 → 解锁 → 手机上点「信任此电脑」。
3. 打开 Sideloadly：
   - 把 `LedgerShell.ipa` 拖到 **IPA** 框；
   - **Apple account** 填你的 Apple ID（建议先到 https://account.apple.com → 登录与安全 → App 专用密码，生成一个填到密码框，避免双重认证卡住）；
   - 点 **Start**，等待下载证书并安装到 iPhone。
4. iPhone 上信任并开启开发者模式：
   - **设置 → 通用 → VPN与设备管理 → 开发者 App → 选你的 Apple ID → 信任**；
   - **设置 → 隐私与安全性 → 开发者模式 → 打开 → 重启并确认**（iOS 16 及以上必须开）。
5. 回到桌面，点新出现的「记账本」图标（蓝色 ¥ 图标）→ 第一次进入同网页版：点「使用 WorkBuddy 账号登录」完成绑定（如果内嵌浏览器里 OAuth 有异常，改用下方的「邮箱验证码」登录）。

## 三、配快捷指令（和咔皮一样）

1. 先把「记账本」App 打开一次（让系统建立快捷指令动作索引）。
2. 打开「快捷指令」App → **+** 新建，命名「记账」，依次添加 3 个动作：
   - **截屏**
   - **从「截屏」获取图像**
   - 搜索 **记账本** → 选 **「识别账单」** → 把「截图」参数点开，选上一步的 **「图像」**
3. **设置 → 辅助功能 → 触控 → 轻点背面 → 双击 → 选「记账」**。
4. 双击背面：自动截屏 → 记账本 App 直接弹出并自动识别 → 弹出结果卡片（分类 / 金额 / 商户 / 时间 / 命中规则），点「知道了」或「去查看」，全程不进 Safari、不点粘贴。

## 四、必须知道的限制

- **免费自签 7 天过期**：到期后 App 打不开，重新连电脑用 Sideloadly 再装一次（约 1 分钟）。想免每周插线，可改用 **AltStore**（电脑常驻 AltServer，同一 Wi-Fi 自动续签）或 **SideStore**（首次配对后手机端自续签）。
- 一个免费 Apple ID 同时最多保留 3 个自签 App。
- 壳里打开的就是线上网页，数据在 WorkBuddy 云空间；「我的 → 重新加载」可强制刷新到最新网页版本。
- 识别、入账、弹窗逻辑都在网页里（`window.__nativeShot` 接口），原生层只负责「接收截图 → 压缩成 JPEG → 交给网页」，不保存任何账单或截图。
- 如果 WorkBuddy 的登录页在 WKWebView 内被拒绝，属平台策略，可先用邮箱验证码登录；若都不行，把截图发我评估改用系统浏览器授权回跳方案。

## 文件说明

| 文件 | 作用 |
|---|---|
| `project.yml` | XcodeGen 工程描述（单一 App target，iOS 17+，竖屏） |
| `LedgerShell/AppDelegate.swift` | 启动入口 |
| `LedgerShell/WebViewController.swift` | WKWebView 壳：加载线上记账本、注入 `__nativeShell`、把截图 dataURL 交给网页 `__nativeShot()` |
| `LedgerShell/ShotBridge.swift` | Intent → WebView 的线程安全交接 |
| `LedgerShell/RecognizeBillIntent.swift` | 快捷指令动作「识别账单」（AppIntent，openAppWhenRun） |
| `LedgerShell/Assets.xcassets/AppIcon.appiconset/icon-1024.png` | 1024 应用图标 |
| `.github/workflows/build-ipa.yml` | 云端 macOS 构建未签名 IPA |
