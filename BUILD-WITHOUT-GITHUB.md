# 不用 GitHub Actions 的打包办法（LedgerShell 原生壳）

原生壳（记账本 App）必须用 macOS + Xcode 编译。下面三条路任选其一，目标都是得到一个 **`LedgerShell.ipa`（未签名）**，然后回到 Windows 用 **Sideloadly** 免费自签装到 iPhone（安装步骤见 `README.md` 第二节）。

---

## 方案一：找一台 Mac 跑一键脚本（最省事、免费）

适合：自己/家人/同事/朋友有一台 Mac（Intel 或 Apple 芯片都行，macOS 13 以上，装了 Xcode）。

1. 把 `native/LedgerShell-build.zip` 发给有 Mac 的人（或拷到 U 盘）。
2. 在 Mac 上解压，打开「终端」，进入解压后的文件夹，执行：
   ```bash
   bash build_ipa.sh
   ```
3. 第一次运行会自动用 Homebrew 安装 XcodeGen（若没装 Homebrew，脚本会提示）；首次编译约 1–3 分钟。
4. 成功后文件夹里会出现 **`LedgerShell.ipa`**，发回 Windows 即可。

> 如果报错：把终端最后 20–40 行发给我（截图或复制文字），我改完代码你再跑一次。
> 若 Xcode 首次使用提示需要同意协议，先在终端执行 `sudo xcodebuild -license accept`，或在 Xcode 里打开一次。

---

## 方案二：租一台云端 Mac，按小时付费（自己动手，无需 GitHub）

适合：没有 Mac 朋友、又想自己搞定。云 Mac 提供浏览器远程桌面，按小时/按次计费（几元到几十元不等，以平台官网为准）。常见可选：**MacinCloud、Scaleway Mac mini、AWS EC2 Mac、国内各类云电脑 Mac 实例**。

流程（各家界面不同，但步骤一致）：
1. 注册并开通一台带 **Xcode** 的 macOS 实例（选较新的 Xcode；确认系统已装 Xcode、能联网）。
2. 进入远程桌面后打开「终端」：
   - 把 `LedgerShell-build.zip` 传上去（用网盘网页/邮件/云盘同步皆可，或在远程浏览器下载你发到聊天里的文件）；
   - 解压后执行 `bash build_ipa.sh`。
3. 看到 `✅ 完成：…/LedgerShell.ipa` 后，把文件下载回本地（网盘上传或云盘同步）。
4. 删除/释放实例（按小时计费的记得停机，避免继续计费）。

不确定选哪家：MacinCloud 有按小时/按天的远程 Mac 方案；Scaleway 的 Mac mini 按小时较便宜但开通门槛稍高；国内云厂商也有 Mac 实例，按官网引导即可。

---

## 方案三：其他免费 CI（需要折腾，可能要多试）

- **Codemagic**：免费额度包含 macOS 构建机，可绑定 Bitbucket/GitLab 仓库，用自定义脚本跑和 `build_ipa.sh` 一样的 `xcodegen` + `xcodebuild` 命令，产物作为 artifact 下载。需要另建一个代码仓库账号并配置 YAML，步骤较多；需要的话我再给你写对应配置。
- 其他 CI 的免费 macOS 额度大多变化频繁，以各平台当前政策为准。

---

## 拿到 IPA 之后（Windows）

1. 安装 **Sideloadly**（https://sideloadly.io）和 Apple 驱动（微软商店的 **Apple Devices** 或 iTunes）。
2. 连接并信任 iPhone → 把 `LedgerShell.ipa` 拖进 Sideloadly → Apple ID 填自己的（建议用 App 专用密码）→ Start。
3. iPhone：设置 → 通用 → VPN与设备管理 → 信任开发者；设置 → 隐私与安全性 → 开发者模式 → 打开并重启。
4. 配快捷指令：截屏 → 从「截屏」获取图像 → 「识别账单」（参数选上一步的「图像」）→ 绑定「轻点背面 ×2」。

---

## 已知风险（提前说明）

- 免费自签 **7 天过期**，到期用 Sideloadly 重装一次；想自动续签可改用 AltStore / SideStore。
- Swift 代码在 Windows 上无法预编译，第一次在真 Mac 上可能出现 1–2 处小报错，把日志发我即可修。
- 壳里的 WorkBuddy 登录若在 WKWebView 中被拒绝，可改用「邮箱验证码」登录；若都不行我再改系统浏览器授权回跳方案。
