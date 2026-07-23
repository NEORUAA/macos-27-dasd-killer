#!/usr/bin/env bash
set -euo pipefail

VERSION="${VERSION:-0.1.1}"
ARCH="${ARCH:-$(uname -m)}"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${OUTPUT_DIR:-$REPO_DIR/outputs}"
DIST_DIR="$REPO_DIR/dist"
RELEASE_NAME="dasd-watchdog-${VERSION}-macos-${ARCH}"
PAYLOAD_DIR="$DIST_DIR/$RELEASE_NAME"
ZIP_PATH="$OUTPUT_DIR/$RELEASE_NAME.zip"

APP_NAME="Dasd Watchdog"
APP_BUNDLE="$PAYLOAD_DIR/app/$APP_NAME.app"

rm -rf "$PAYLOAD_DIR"
mkdir -p "$PAYLOAD_DIR/bin" "$PAYLOAD_DIR/launchd" "$PAYLOAD_DIR/app" "$OUTPUT_DIR"

install -m 755 "$REPO_DIR/watchdog/dasd-watchdog.sh" "$PAYLOAD_DIR/bin/dasd-watchdog"
xcrun clang -O2 -Wall -Wextra -o "$PAYLOAD_DIR/bin/dasd-footprint" "$REPO_DIR/watchdog/dasd-footprint.c"
codesign --force --sign - "$PAYLOAD_DIR/bin/dasd-footprint" >/dev/null
install -m 644 "$REPO_DIR/launchd/com.local.dasd-watchdog.plist" "$PAYLOAD_DIR/launchd/com.local.dasd-watchdog.plist"

"$REPO_DIR/menubar/scripts/build_app.sh" >/dev/null
/usr/bin/ditto "$REPO_DIR/dist/$APP_NAME.app" "$APP_BUNDLE"

cat > "$PAYLOAD_DIR/install.sh" <<'INSTALL'
#!/bin/zsh
set -eu

SCRIPT_DIR="${0:A:h}"
UID_VALUE="$(/usr/bin/id -u)"

THRESHOLD_MB="${THRESHOLD_MB:-1024}"
START_INTERVAL_SECONDS="${START_INTERVAL_SECONDS:-60}"
TERM_GRACE_SECONDS="${TERM_GRACE_SECONDS:-5}"

for value_name in THRESHOLD_MB START_INTERVAL_SECONDS TERM_GRACE_SECONDS; do
  value="${(P)value_name}"
  if ! [[ "$value" == <-> ]]; then
    echo "$value_name must be an integer, got: $value" >&2
    exit 2
  fi
done

sudo /usr/bin/install -d -m 755 /usr/local/sbin
sudo /usr/bin/install -m 755 "$SCRIPT_DIR/bin/dasd-watchdog" /usr/local/sbin/dasd-watchdog
sudo /usr/bin/install -m 755 "$SCRIPT_DIR/bin/dasd-footprint" /usr/local/sbin/dasd-footprint

sudo /usr/bin/install -m 644 "$SCRIPT_DIR/launchd/com.local.dasd-watchdog.plist" /Library/LaunchDaemons/com.local.dasd-watchdog.plist
sudo /usr/sbin/chown root:wheel /Library/LaunchDaemons/com.local.dasd-watchdog.plist
sudo /usr/libexec/PlistBuddy -c "Set :EnvironmentVariables:THRESHOLD_MB $THRESHOLD_MB" /Library/LaunchDaemons/com.local.dasd-watchdog.plist
sudo /usr/libexec/PlistBuddy -c "Set :EnvironmentVariables:TERM_GRACE_SECONDS $TERM_GRACE_SECONDS" /Library/LaunchDaemons/com.local.dasd-watchdog.plist
sudo /usr/libexec/PlistBuddy -c "Set :StartInterval $START_INTERVAL_SECONDS" /Library/LaunchDaemons/com.local.dasd-watchdog.plist

sudo /bin/launchctl bootout system /Library/LaunchDaemons/com.local.dasd-watchdog.plist 2>/dev/null || true
sudo /bin/launchctl bootstrap system /Library/LaunchDaemons/com.local.dasd-watchdog.plist
sudo /bin/launchctl enable system/com.local.dasd-watchdog
sudo /bin/launchctl kickstart -k system/com.local.dasd-watchdog

/bin/mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
/bin/rm -rf "$HOME/Applications/Dasd Watchdog.app"
/usr/bin/ditto "$SCRIPT_DIR/app/Dasd Watchdog.app" "$HOME/Applications/Dasd Watchdog.app"

/bin/cat > "$HOME/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.local.dasd-watchdog-menubar</string>
  <key>ProgramArguments</key>
  <array>
    <string>$HOME/Applications/Dasd Watchdog.app/Contents/MacOS/DasdWatchdogMenuBar</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
PLIST

/bin/launchctl bootout "gui/$UID_VALUE" "$HOME/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist" 2>/dev/null || true
/bin/launchctl bootstrap "gui/$UID_VALUE" "$HOME/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist"
/bin/launchctl enable "gui/$UID_VALUE/com.local.dasd-watchdog-menubar"
/bin/launchctl kickstart -k "gui/$UID_VALUE/com.local.dasd-watchdog-menubar"

echo "安装完成。当前策略：每 ${START_INTERVAL_SECONDS}s 检查一次，dasd footprint >= ${THRESHOLD_MB} MB 时终止。"
INSTALL

cat > "$PAYLOAD_DIR/uninstall.sh" <<'UNINSTALL'
#!/bin/zsh
set -eu

UID_VALUE="$(/usr/bin/id -u)"

/bin/launchctl bootout "gui/$UID_VALUE" "$HOME/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist" 2>/dev/null || true
/usr/bin/pkill -x DasdWatchdogMenuBar 2>/dev/null || true
/bin/rm -f "$HOME/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist"
/bin/rm -rf "$HOME/Applications/Dasd Watchdog.app"

sudo /bin/launchctl bootout system /Library/LaunchDaemons/com.local.dasd-watchdog.plist 2>/dev/null || true
sudo /bin/rm -f /Library/LaunchDaemons/com.local.dasd-watchdog.plist
sudo /bin/rm -f /usr/local/sbin/dasd-watchdog /usr/local/sbin/dasd-footprint
sudo /bin/rm -f /var/tmp/dasd-watchdog.state /var/tmp/dasd-watchdog-last-kill.state

echo "已卸载 dasd-watchdog。"
UNINSTALL

cat > "$PAYLOAD_DIR/README.md" <<README
# dasd-watchdog $VERSION

这是 macOS 27 beta \`dasd\` 内存异常增长的临时缓解工具。背景讨论见 V2EX 原贴：

https://www.v2ex.com/t/1224587

## 这个包里有什么

- \`bin/dasd-watchdog\`：root LaunchDaemon 定时执行的轻量守护脚本
- \`bin/dasd-footprint\`：已编译 helper，用 \`proc_pid_rusage\` 读取 Activity Monitor 同口径的 \`phys_footprint\`
- \`app/Dasd Watchdog.app\`：菜单栏状态工具
- \`install.sh\`：安装守护进程和菜单栏 app
- \`uninstall.sh\`：卸载

构建架构：\`$ARCH\`

## 安装

如果从浏览器下载后 macOS 阻止运行，可先在解压后的目录执行：

\`\`\`zsh
xattr -dr com.apple.quarantine .
\`\`\`

然后安装：

\`\`\`zsh
./install.sh
\`\`\`

默认策略：每 60 秒检查一次，\`dasd\` 的 \`phys_footprint\` 超过 1024 MB 时终止。
watchdog 只会处理 root 用户运行的 \`/usr/libexec/dasd\`，发送信号前会再次核对 PID 身份。终止后会重新取样，因此菜单中的“当前”代表新进程，而被终止前的数值只显示在“上次”。

可自定义：

\`\`\`zsh
THRESHOLD_MB=2048 START_INTERVAL_SECONDS=60 ./install.sh
\`\`\`

## 卸载

\`\`\`zsh
./uninstall.sh
\`\`\`

## 查看状态

\`\`\`zsh
cat /var/tmp/dasd-watchdog.state
log show --predicate 'process == "dasd-watchdog"' --last 1h
\`\`\`

## 注意

这个包是 ad-hoc 签名、未 notarize 的本地工具，不是 Apple 官方修复。它会终止系统 \`dasd\` 进程，通常 launchd 会自动重启该进程。菜单栏 app 只读取 watchdog 写出的状态文件，不直接读取 root 进程。
README

chmod +x "$PAYLOAD_DIR/install.sh" "$PAYLOAD_DIR/uninstall.sh"
find "$PAYLOAD_DIR" -name ".DS_Store" -delete
xattr -cr "$PAYLOAD_DIR" 2>/dev/null || true

rm -f "$ZIP_PATH"
(cd "$DIST_DIR" && /usr/bin/zip -qry -X "$ZIP_PATH" "$RELEASE_NAME")

echo "$ZIP_PATH"
