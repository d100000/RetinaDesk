# RetinaDesk · Mac 无显示器远程桌面

[![macOS 14 及以上](https://img.shields.io/badge/macOS-14%2B-333333)](#快速安装) [![Universal 2](https://img.shields.io/badge/Universal_2-Apple_Silicon_%2B_Intel-176B57)](#快速安装) [![Objective-C](https://img.shields.io/badge/Objective--C-CoreGraphics-2563A6)](#开发语言与源码) [![v1.2 发布说明](https://img.shields.io/badge/release-v1.2-6941A5)](https://github.com/d100000/RetinaDesk/releases/tag/v1.2)

**Mac mini 不接显示器，也能给网易 UU 远程提供 4K HiDPI 桌面。** 在无头 Mac（被控端）上运行 RetinaDesk，它会创建一台可被 UU 选中的虚拟显示器。你可以在菜单栏调整桌面分辨率，选 2K 或 4K，也可以保留熟悉的文字大小，让字体和图标以双倍精度渲染。

*A macOS virtual display for headless Mac mini setups. Use a 2K or 4K HiDPI desktop with NetEase UU Remote or macOS Screen Sharing.*

**[下载 Mac 安装盘（DMG）](https://github.com/d100000/RetinaDesk/raw/refs/heads/downloads/RetinaDesk-1.2-Mac.dmg)** · [下载 ZIP](https://github.com/d100000/RetinaDesk/raw/refs/heads/downloads/RetinaDesk-4K-Mac.zip) · [发布记录与 SHA-256 校验值](RELEASES.md)

[快速安装](#快速安装) · [UU 远程设置](#用另一台-mac-通过网易-uu-远程连接) · [分辨率对照](#分辨率怎么选) · [开发与源码](#开发语言与源码) · [常见问题](#常见问题)

## 快速安装

1. **在被控 Mac 上**登录桌面，打开上方的 DMG，双击安装盘里的 `Install.command`。使用 ZIP 时，先完整解压，再双击同名脚本。
2. 点菜单栏的显示器图标。首次安装默认启用 **4K HiDPI**，菜单顶部应显示 **「桌面 1920 × 1080，渲染 3840 × 2160」**。
3. 在另一台电脑上连接这台 Mac，从 UU 的显示屏列表选 **RetinaDesk**。以后登录被控 Mac 时，应用会自动启动并恢复上次的设置。

安装包支持 **macOS 14 或更高版本**，包含 Apple 芯片和 Intel 两种架构，安装时无需 Xcode。应用位于 `~/Applications/RetinaDesk.app`。也可使用[备用 ZIP 下载](https://drive.google.com/file/d/1JbgFV6tT9hU6g0fKRB5f5x1YuKl5ivF_/view)。

## 用另一台 Mac 通过网易 UU 远程连接

| 在哪里设置 | 操作 | 如何确认 |
| --- | --- | --- |
| **被控 Mac**（例如没接显示器的 Mac mini） | 点 RetinaDesk 菜单 →「UU 远程画面源 · Mac HiDPI」→ **4K** | 菜单顶部的渲染尺寸为 **3840 × 2160** |
| **控制端 Mac**（你眼前这台） | 打开 UU 远程窗口右上角的「控制中心」，在「显示屏」选 **RetinaDesk**，把「分辨率」设为「跟随被控端」 | 「画质」里选择可用的 **蓝光（4K）**。使用 2K 画面源时选 **超清（2K）**。档位名称以客户端为准 |

RetinaDesk 菜单显示的是被控 Mac 实际渲染的像素。若那里已是 4K，而远端仍然模糊，先检查 UU 当前采集的显示器和画质档位，再检查控制端窗口的缩放比例。实际传输画质还受两端客户端和网络条件影响。[网易 UU 远程电脑操作指南](https://uuyc.163.com/help/20241203/40220_1197651.html)

### 用命令切换画面源

已安装 RetinaDesk 并启用虚拟屏后，可在**被控 Mac** 的终端执行下面任意一条。命令会打印切换后的实际尺寸，同一活动虚拟屏在切换时保留显示器 ID。

```sh
~/Applications/RetinaDesk.app/Contents/MacOS/RetinaDesk --uu-source 4k
~/Applications/RetinaDesk.app/Contents/MacOS/RetinaDesk --uu-source 2k
```

也可以双击安装包里的 `UU远程高清.command`，按提示输入 `4` 或 `2`。

## 分辨率怎么选

**想让文字更清晰**，先选「UU 远程画面源」里的 **4K**。**想在一屏放下更多窗口**，看表里的「桌面大小」。例如同为 3840 × 2160 渲染像素，4K HiDPI 提供 1920 × 1080 点的布局，每个桌面点用 2 × 2 个像素绘制。4K 标准模式则提供 3840 × 2160 点的工作区。

| 菜单分组 | 桌面大小（点） | Mac 渲染尺寸（像素） | 适用场景 |
| --- | ---: | ---: | --- |
| UU 画面源 · 2K HiDPI | 1280 × 720 | 2560 × 1440 | 远程阅读，偏好大字 |
| **UU 画面源 · 4K HiDPI** | **1920 × 1080** | **3840 × 2160** | **默认选择，兼顾文字大小和清晰度** |
| 大桌面 HiDPI · 2K 桌面 | 2560 × 1440 | 5120 × 2880 | 多窗口，保留双倍精度 |
| 大桌面 HiDPI · 4K 桌面 | 3840 × 2160 | 7680 × 4320 | 更大工作区，保留双倍精度 |
| 标准 · 2K | 2560 × 1440 | 2560 × 1440 | 原生 2K，1× 缩放 |
| 标准 · 4K | 3840 × 2160 | 3840 × 2160 | 原生 4K，1× 缩放 |

## 开发语言与源码

应用使用 **Objective-C** 编写。**AppKit** 提供菜单栏界面，**CoreGraphics** 创建虚拟显示器、应用分辨率并读回实际显示模式。构建与打包使用 **Bash**，画面源选择和验证入口使用 **zsh**。虚拟显示器的创建接口没有公开 SDK 声明，系统升级后可用自检脚本验证兼容性。[Chromium 对同组接口的使用示例](https://chromium.googlesource.com/chromium/src/+/HEAD/ui/display/mac/test/virtual_display_util_mac.mm)

| 源文件 | 职责 |
| --- | --- |
| [Sources/main.m](Sources/main.m) | 菜单栏入口、2K/4K 选择、用户偏好和命令行参数 |
| [Sources/ScreenClient.m](Sources/ScreenClient.m) | 启动持有虚拟显示器的子进程，通过管道发送模式切换请求并接收结果 |
| [Sources/VirtualScreen.m](Sources/VirtualScreen.m) · [接口声明](Sources/VirtualScreen.h) | 定义六档模式，创建虚拟显示器，切换后核对桌面点数与渲染像素 |
| [Sources/check.m](Sources/check.m) | 枚举在线显示器、核对指定模式，并在独立测试屏上验证六档切换 |

<details>
<summary>代码示例 · 菜单如何区分桌面尺寸与渲染尺寸？</summary>

同一个 `CGDisplayModeRef` 提供两组尺寸。菜单用下面四个 CoreGraphics 调用读取当前模式，因此可以同时展示 1080p 布局和 4K 渲染。

```objc
size_t desktopWidth  = CGDisplayModeGetWidth(mode);
size_t desktopHeight = CGDisplayModeGetHeight(mode);
size_t pixelWidth    = CGDisplayModeGetPixelWidth(mode);
size_t pixelHeight   = CGDisplayModeGetPixelHeight(mode);
```

</details>

### 从源码构建与验证

在安装了 Xcode Command Line Tools 的 Mac 上运行以下命令。构建产物位于 `build/RetinaDesk.app`。

```sh
git clone https://github.com/d100000/RetinaDesk.git
cd RetinaDesk
./build.command
```

在已登录的图形桌面中，从源码目录运行验证工具。检查 `4k` 前先启用 4K 画面源，也可换成 `2k` 来核对另一档。

```sh
./verify.command               # 列出当前在线显示器
./verify.command --status      # 查看 RetinaDesk 当前模式
./verify.command --status 4k   # 核对 1920 × 1080 点和 3840 × 2160 像素
./verify.command --self-test   # 创建独立测试屏，切换六档后释放
```

分发时先运行 `./package.command` 生成通用 ZIP，再运行 `./package-dmg.command` 将它制成安装盘。两个文件都在 `dist/` 下。

## 常见问题

<details>
<summary>UU 显示了另一块虚拟屏，怎么选回 RetinaDesk？</summary>

先在被控 Mac 的菜单栏确认 RetinaDesk 已启用，再回到控制端 UU 的「控制中心 → 显示屏」重新选择。如果列表里也有 UU 自己创建的虚拟屏，可检查 UU 的「自动创建虚拟屏」设置。
</details>

<details>
<summary>开机后什么时候可以使用？能用 macOS 自带的屏幕共享吗？</summary>

虚拟屏从用户登录图形桌面后开始工作。启用了 FileVault 的 Mac 需要先完成开机解锁。使用 macOS「屏幕共享」时，选择「标准」连接，再从「显示」菜单选 RetinaDesk。[Apple 屏幕共享使用说明](https://support.apple.com/zh-cn/guide/mac-help/mh14066/mac)
</details>

<details>
<summary>首次打开提示无法验证开发者，怎么处理？</summary>

当前版本采用本地签名，尚未经过 Apple 公证。可在发布记录核对安装包的 SHA-256。确认来源后，按 Apple 的说明处理该应用的首次打开提示。[发布校验值](RELEASES.md) · [Apple 打开应用指南](https://support.apple.com/zh-cn/102445)
</details>

<details>
<summary>远程使用中如何更新、停用或卸载？</summary>

正在通过 UU 使用这块屏幕时，可从新版安装包目录运行 `./Install.command update-live`，当前会话可以继续使用，菜单在 RetinaDesk 下次启动时更新。临时停用可选菜单中的「停用虚拟显示器」，下次选一个分辨率即可恢复。卸载时双击安装包内的 `Uninstall.command`，它会移除当前用户的应用和登录项。
</details>
