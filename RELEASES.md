# RetinaDesk 发布记录

## v1.2

在没有实体显示器的 Mac 上创建虚拟屏幕，支持网易 UU 远程与 macOS 屏幕共享。首次安装默认启用 4K HiDPI，桌面为 1920 × 1080 点，渲染为 3840 × 2160 像素。也可在被控 Mac 的菜单栏切换为 2K HiDPI。

面向 macOS 14 及以上版本。两个安装包均包含同一个 Apple 芯片和 Intel 通用应用。

| 下载 | 安装方法 | SHA-256 |
| --- | --- | --- |
| [Mac 安装盘（DMG）](https://github.com/d100000/RetinaDesk/raw/5819a6b2b0d23a513350baf9e0e48fa45c584abd/RetinaDesk-1.2-Mac.dmg) | 打开磁盘映像，双击 `Install.command` | `c9f056da4406c1febfc8b700782d56489ff8f2838a524450109e75e2dfca29c9` |
| [Mac 压缩包（ZIP）](https://github.com/d100000/RetinaDesk/raw/5819a6b2b0d23a513350baf9e0e48fa45c584abd/RetinaDesk-4K-Mac.zip) | 完整解压后，双击 `Install.command` | `3a90a106fea4512d4f6e04f8b9022faa799f14a27dea30d65483f08210996b4e` |

应用安装在被控 Mac 的 `~/Applications`，在该用户登录桌面后启动。打开另一台电脑上的 UU 远程，选择 RetinaDesk 显示器，再选择可用的 4K 画质。完整操作见[使用说明](README.md#用另一台-mac-通过网易-uu-远程连接)。

应用采用本地签名，尚未经过 Apple 公证。[GitHub v1.2 发布页](https://github.com/d100000/RetinaDesk/releases/tag/v1.2)
