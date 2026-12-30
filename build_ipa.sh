#!/bin/bash
# 记账本原生壳 LedgerShell：在 macOS 上一键生成未签名 IPA
# 用法：把整个 native/ios 文件夹拷到 Mac 上，在「终端」里执行：
#   bash build_ipa.sh
# 生成结果：当前目录下的 LedgerShell.ipa（拖回 Windows 用 Sideloadly 自签安装）

set -u
cd "$(dirname "$0")"

echo "== 1/4 检查 Xcode =="
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 没找到 Xcode。请先在 Mac 的 App Store 安装 Xcode，打开一次并同意许可协议后再运行本脚本。"
  exit 1
fi
xcodebuild -version || true

echo "== 2/4 检查 XcodeGen =="
if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "正在通过 Homebrew 安装 XcodeGen（第一次可能需要几分钟）…"
    brew install xcodegen || { echo "❌ 安装 XcodeGen 失败；请手动到 https://github.com/yonaskolb/XcodeGen/releases 下载后重试，把报错发我。"; exit 1; }
  else
    echo "❌ 没有 XcodeGen，也没有 Homebrew。请先安装 Homebrew（https://brew.sh），或在 XcodeGen 的 Releases 页面下载 xcodegen 二进制放到 /usr/local/bin 后重跑。"
    exit 1
  fi
fi
echo "XcodeGen: $(xcodegen --version 2>&1 | head -1)"

echo "== 3/4 生成 Xcode 工程并编译（未签名）=="
xcodegen generate || { echo "❌ xcodegen generate 失败"; exit 1; }
rm -rf build Payload LedgerShell.ipa
LOG="$PWD/build.log"
xcodebuild -project LedgerShell.xcodeproj -scheme LedgerShell -configuration Release -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  build > "$LOG" 2>&1
STATUS=$?
tail -25 "$LOG"
if [ $STATUS -ne 0 ]; then
  echo "❌ 编译失败。把上面的日志或 $LOG 最后 40 行发给管理员，我来改代码。"
  exit $STATUS
fi

APP=$(find build/Build/Products/Release-iphoneos -maxdepth 1 -name "*.app" | head -1)
if [ -z "$APP" ] || [ ! -d "$APP" ]; then
  echo "❌ 没找到编译好的 .app，请把 $LOG 最后 40 行发给我。"
  exit 1
fi
echo "已生成 App：$APP"

echo "== 4/4 打包未签名 IPA =="
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry LedgerShell.ipa Payload
rm -rf Payload
ls -lh LedgerShell.ipa
echo ""
echo "✅ 完成：$(pwd)/LedgerShell.ipa"
echo "把这个文件发回 Windows，用 Sideloadly 免费自签安装到 iPhone（步骤见 README.md）。"
