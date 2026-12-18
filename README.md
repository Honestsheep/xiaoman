# 小满 · XiaoMan

A tiny thing that lives in a corner of your desktop, and writes down what you did today. macOS and Windows.

桌面角落里的一个小东西，它把你不在的时候发生的事，写成日记等你回来读。

**macOS 1.8 MB / Windows 1.2 MB · ~80 MB RAM · 双端都是原生实现，不是套壳 · macOS 13+ · Windows 10/11**

![桌面上的小满](screenshots/01-desktop.png)

---

## 镜像 / Mirrors

两边内容同步，任选一个下载：

| 仓库 | 地址 |
|---|---|
| Gitee（主） | https://gitee.com/dongyang-ai/xiaoman |
| GitHub（镜像） | https://github.com/Honestsheep/xiaoman |

> GitHub 上的发行包文件名是 ASCII 的 `XiaoMan-1.0-…`，Gitee 上是 `小满-1.0-…`，是同一个包。

## 下载 / Download

去 **[Releases](../../releases/latest)** 拿，按系统选一个：

| 系统 | 文件 | 大小 |
|---|---|---|
| macOS 13+（Apple Silicon / Intel 通用） | `小满-1.0-macOS-universal.dmg` | 1.3 MB |
| Windows 10 / 11 64 位 | `小满-1.0-Windows-x64.zip` | 0.5 MB |

> **两个包都没买代码签名证书，第一次打开系统会拦一下。拦的是证书，不是病毒。**
>
> **macOS**：ad-hoc 签名、未公证。系统设置 → 隐私与安全性 → 在"安全性"里点 **仍要打开**；
> 或用终端 `xattr -dr com.apple.quarantine /Applications/小满.app`。
>
> **Windows**：解压后双击 `XiaoMan.exe`，SmartScreen 弹"Windows 已保护你的电脑"，
> 点「更多信息」→「仍要运行」。不要直接在压缩包里双击——那会解到临时目录。
>
> 两个包里的 `先读我.txt` 写的是同一件事：它会动哪些文件、它不联网、怎么卸掉。

---

## 它做什么

- **待在角落。** 不在 Dock 里，不抢焦点，不吃键鼠。
- **点它会应。** 点一下它会说句话；连着点五下，它只回一个"欸。"
- **会躲也会回来。** 你走开一会儿，它挪到角落躲起来；鼠标一动，它又挪回来。
- **提醒你站起来。** 坐太久它会说走两步，但你人不在的时候它不会对着空椅子说话。
- **写日记。** 不是随机抽句子——是真的数字：今天开了多少个 App、在哪个里待最久、几点第一次见你、中间离开过几次。
- **你可以写给它。** 菜单里输入一句话，它立刻回你，晚些时候还会用自己的口吻把这句话写进当天的日记。

| 日记卡片 | 设置面板 | 回信 |
|---|---|---|
| ![](screenshots/02-diary.png) | ![](screenshots/03-settings.png) | ![](screenshots/04-reply.png) |

---

## 为什么这么小

纯 **Swift + AppKit**，用 **Core Graphics** 画矢量图形。**一张美术素材都没有**，团子是代码画出来的。

```
14 个文件 · 2,880 行 Swift · 磁盘 1.8 MB · 常驻内存约 78 MB
依赖：AppKit、CoreGraphics、Foundation。就这三个。
```

没有引擎，没有网页壳，没有包管理器，没有 `node_modules`，没有打包器。

用 Electron 做同类东西，光空壳就占 100–300 MB 内存。这个是一个二进制往 `NSWindow` 里画图。

---

## 它不做什么（这条你可以自己验）

```bash
# 没有任何网络代码
grep -rE 'URLSession|NSURLConnection|Network\.|CFNetwork|socket' macos/Sources/
# → 无输出

# 没有截屏，没有窗口列表抓取
grep -rE 'CGDisplayStream|CGWindowList|AVCapture' macos/Sources/
# → 无输出
```

- 不联网、不登录、无统计 SDK、无崩溃上报、无自动更新轮询。
- 只读**哪个 App 在前台、待了多久**（`NSWorkspace.didActivateApplicationNotification` + 一个 20 秒采样 Timer）。
  不读窗口标题、不读窗口内容、不读键盘、不抓像素。
- 数据只写两个本地目录：
  - `~/Documents/小满/` — 日记、你写给它的句子
  - `~/Library/Application Support/小满/` — 皮肤、设置

卸载 = 拖进废纸篓，再删掉上面两个文件夹，不留任何东西。

---

## 自己编译 / Build from source

```bash
cd macos
./build.sh          # → macos/build/小满.app（arm64 + x86_64 通用）
```

需要 Xcode 命令行工具。无 SPM 依赖、无 CocoaPods、无 Carthage。

Windows 版在 `windows/`，是 C# + WPF（net48）另外写的一份实现，不是同一套代码：
用 Visual Studio 或 `dotnet build` 打开 `windows/XiaoMan.csproj`。

---

## 关于签名（为什么会有 Gatekeeper 提示）

这个仓库里的构建用 ad-hoc 签名（`codesign --sign -`），能本地跑，但分发时会被 Gatekeeper 拦。
要正式发布需要：

1. Apple Developer Program（$99/年）拿到 Developer ID 证书
2. `codesign --options runtime --timestamp --sign "Developer ID Application: …"`
3. `xcrun notarytool submit` + `xcrun stapler staple`

这一步还没做。等这个项目值得花这笔钱的时候会补上，补上之后已经下载过的人可以免费换签名版。

---

## License

个人使用许可：可以装在自己拥有的所有 Mac 上，可以录视频、发截图、分享皮肤文件。
请勿重新分发安装包到其他下载站，或改名后作为自己的产品发布。详见 [LICENSE](LICENSE)。
