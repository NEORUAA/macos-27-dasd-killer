# dasd-watchdog

项目背景：V2EX 原贴 [macOS 27 dasd 进程内存占用80 多GB](https://www.v2ex.com/t/1224587)。

macOS 27 beta2 上 `dasd` 进程可能出现内存泄漏。本项目提供一个轻量 watchdog：定时读取 `dasd` 的 Activity Monitor 同口径内存占用，超过阈值后终止该进程，并提供一个菜单栏小工具查看当前状态。

## 功能

- 默认每 60 秒检查一次 `dasd`。
- 默认阈值为 1024 MB，超过后先发送 `TERM`，短暂等待后仍未退出才发送 `KILL`。
- 使用 `proc_pid_rusage` 的 `ri_phys_footprint`，更接近活动监视器“记忆体”列；不使用 `top`、`vmmap` 或高频轮询。
- 只处理 root 用户运行的 `/usr/libexec/dasd`，每次发送信号前都会重新核对 PID 身份。
- kill 后立即重新读取新进程的占用，菜单中的“当前”不会保留被终止进程的旧数值。
- root `LaunchDaemon` 负责检测和终止进程。
- 用户级菜单栏 app 显示当前占用、阈值、上次 kill 时间、上次检查时间，并提供刷新和退出按钮。

## 目录

```text
watchdog/   守护脚本和 phys_footprint helper 源码
launchd/    系统级 LaunchDaemon plist
menubar/    SwiftPM 菜单栏 app 源码
scripts/    安装和卸载脚本
```

## 环境

- macOS 27 beta。
- 已安装 Xcode 或 Command Line Tools，安装脚本会用 `xcrun clang` 编译 `dasd-footprint` helper。
- 安装守护进程需要管理员密码。

## 安装

克隆仓库后执行：

```zsh
./scripts/install-dasd-watchdog.sh
./scripts/install-dasd-watchdog-menubar.sh
```

第一条命令安装系统级 watchdog：

- `/usr/local/sbin/dasd-watchdog`
- `/usr/local/sbin/dasd-footprint`
- `/Library/LaunchDaemons/com.local.dasd-watchdog.plist`

第二条命令会构建菜单栏 app，并安装到：

- `~/Applications/Dasd Watchdog.app`
- `~/Library/LaunchAgents/com.local.dasd-watchdog-menubar.plist`

## 自定义阈值

默认超过 1024 MB 终止 `dasd`。安装时可以覆盖：

```zsh
THRESHOLD_MB=2048 START_INTERVAL_SECONDS=60 ./scripts/install-dasd-watchdog.sh
```

可用环境变量：

- `THRESHOLD_MB`：内存阈值，单位 MB，默认 `1024`。
- `START_INTERVAL_SECONDS`：检查间隔，单位秒，默认 `60`。
- `TERM_GRACE_SECONDS`：发送 `TERM` 后等待多久再发送 `KILL`，默认 `5`。

## 状态和日志

状态文件：

```zsh
/var/tmp/dasd-watchdog.state
/var/tmp/dasd-watchdog-last-kill.state
```

查看日志：

```zsh
log show --predicate 'process == "dasd-watchdog"' --last 1h
```

状态文件中的 `metric=phys_footprint` 表示当前值使用的是活动监视器更接近的内存口径；如果 helper 不可用，脚本才会 fallback 到 `rss_fallback`。

## 卸载

```zsh
./scripts/uninstall-dasd-watchdog-menubar.sh
./scripts/uninstall-dasd-watchdog.sh
```

## 注意

菜单栏 app 不直接读取 root 进程的 footprint，也不负责 kill；它只读取 root watchdog 最近一次写入的状态文件。因此菜单栏显示最多可能落后一个检查周期。
