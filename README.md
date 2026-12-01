# RetinaDesk

RetinaDesk 让没接显示器的 Mac mini 和其他 Mac 也能通过网易 UU 远程或屏幕共享提供 **2K / 4K HiDPI** 桌面。登录被控 Mac 后，点菜单栏的显示器图标即可切换分辨率。

## 在其他 Mac 上安装

**系统要求**为 macOS 14 或更高版本，支持 Apple 芯片和 Intel 处理器。安装包已包含编译好的应用。

1. 在**被控 Mac** 上下载并双击打开 [Mac 安装盘（DMG）](https://github.com/d100000/RetinaDesk/raw/refs/heads/downloads/RetinaDesk-1.2-Mac.dmg)。
2. 在打开的安装盘里双击 `Install.command`。安装完成后即可推出安装盘。
3. 在控制端的 UU 远程窗口里选择 **RetinaDesk** 显示器，在「画质」中选择可用的 4K 档位。

也可以下载 ZIP，完整解压后双击里面的 `Install.command`。[ZIP 安装包](https://github.com/d100000/RetinaDesk/raw/refs/heads/downloads/RetinaDesk-4K-Mac.zip) · [Google Drive 备用 ZIP](https://drive.google.com/file/d/1JbgFV6tT9hU6g0fKRB5f5x1YuKl5ivF_/view) · [v1.2 发布说明与校验值](RELEASES.md)

首次安装默认启用 **4K HiDPI**。打开被控 Mac 的 RetinaDesk 菜单，看到「桌面 1920 × 1080，渲染 3840 × 2160」即表示设置成功。应用采用本地签名，尚未经过 Apple 公证。首次打开若收到系统提示，可参阅 [Apple 关于打开应用的说明](https://support.apple.com/zh-cn/102445)。

## 用另一台 Mac 通过网易 UU 远程连接

在 **Mac mini** 的 RetinaDesk 菜单中找到「UU 远程画面源 · Mac HiDPI」，选择 **2K** 或 **4K**。也可以双击项目里的 `UU远程高清.command` 切换当前虚拟屏。它会记住选择，切换时保留同一个显示器 ID。

| Mac mini 的画面源 | macOS 桌面大小 | Mac 渲染像素 | 控制端 UU 的画质档位 |
| --- | --- | --- | --- |
| 2K HiDPI | 1280 × 720 点 | 2560 × 1440 | 超清（2K） |
| 4K HiDPI | 1920 × 1080 点 | 3840 × 2160 | 蓝光（4K） |

在**控制端 Mac** 的 UU 远程窗口里打开右上角「控制中心」。在「显示屏」选 RetinaDesk（只有一台时沿用当前屏），把「分辨率」设为「跟随被控端」，然后在「画质」里选对应档位。Mac 版 UU 4.48.4 的「高清」对应 1080P。控制端可选档位以实际界面为准；Mac 菜单报告的是画面源的渲染像素。

如果 UU 显示的是它自己创建的虚拟屏，可在控制端检查「自动创建虚拟屏」设置，改用 RetinaDesk。设置入口见[网易 UU 远程电脑操作指南](https://uuyc.163.com/help/20241203/40220_1197651.html)。

正在通过 UU 连接时可用 `./Install.command update-live` 更新已安装的应用。新版命令可以立即使用，新版菜单会在 RetinaDesk 下次启动时出现。

## 安装与使用

1. 双击 `Install.command`。应用会放在当前用户的 `~/Applications`，立即启动，并在以后登录桌面时启动。也可以直接打开 `build/RetinaDesk.app` 临时使用。
2. 在远程客户端选择 **RetinaDesk** 显示器。如果使用另一台 Mac 的「屏幕共享」，请选择「标准」连接。在菜单「显示」中可以选择目标显示器并调节缩放与画质。
3. 在被控 Mac 的菜单栏选择显示模式。菜单顶部显示系统实际报告的桌面尺寸和渲染像素。首次启动默认使用 **1920 × 1080 桌面，3840 × 2160 渲染像素**，以后恢复上次成功选择的模式。

| 菜单中的桌面尺寸 | 渲染像素 | 用途 |
| --- | --- | --- |
| 1280 × 720，HiDPI | 2560 × 1440 | 在 2K 画面中使用较大的文字 |
| 1920 × 1080，HiDPI | 3840 × 2160 | 在 4K 画面中使用较大的文字 |
| 2560 × 1440，HiDPI | 5120 × 2880 | 2K 桌面空间，双倍精度渲染 |
| 3840 × 2160，HiDPI | 7680 × 4320 | 4K 桌面空间，双倍精度渲染 |
| 2560 × 1440，标准 | 2560 × 1440 | 原生 2K |
| 3840 × 2160，标准 | 3840 × 2160 | 原生 4K |

HiDPI 为每个桌面点渲染 2 × 2 个像素。远程画面的传输分辨率、流畅度和最终清晰度还取决于客户端、缩放比例与连接质量。FileVault 开机解锁发生在用户登录前，虚拟显示器从登录图形桌面后开始工作。

「停用虚拟显示器」会记住停用状态，再选一个分辨率即可重新启用。「退出 RetinaDesk」会结束这次运行。双击 `Uninstall.command` 可移除安装的应用和登录项。

## 构建与验证

使用 macOS 14 或更新版本，源码构建需要 Xcode Command Line Tools。项目通过系统内置的 CoreGraphics 虚拟显示接口创建显示器。这组创建接口没有公开 SDK 声明，macOS 更新后可用下列命令复测。

```sh
./build.command                # 编译并进行本地签名
./package.command              # 生成便于传给其他 Mac 的 ZIP
./package-dmg.command          # 将已打包的 ZIP 制作成 Mac 安装盘
./verify.command               # 列出当前图形会话的在线显示器
./verify.command --status      # 检查正式虚拟屏、实际尺寸和活动状态
./verify.command --status 4k   # 核对 1920 × 1080 点和 3840 × 2160 像素；2k 检查另一档
./verify.command --self-test   # 创建独立测试屏，往返切换六档后释放
```

在已登录桌面的「终端」运行显示检查。测试期间会短暂出现第二台名为 RetinaDesk Test 的虚拟显示器。

[Apple 屏幕共享使用说明](https://support.apple.com/zh-cn/guide/mac-help/mh14066/mac) · [Chromium 使用的 CoreGraphics 虚拟显示接口](https://chromium.googlesource.com/chromium/src/+/HEAD/ui/display/mac/test/virtual_display_util_mac.mm)
