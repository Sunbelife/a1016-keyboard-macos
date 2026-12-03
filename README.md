# Apple Wireless Keyboard A1016：Mac 配对与功能键设置

这是苹果第一代白色无线键盘，透明底壳、背面滑动开关，使用四节 AA 电池。我们在一台 M6 Mac mini 上用内置蓝牙完成了首次配对，确认系统加载了键盘驱动，并用实体键盘打字成功。成功环境为 macOS 27.3 Beta（26C5035r）和 blueutil 2.14.0。其他 macOS 版本的表现可能不同。[English guide](README.en.md)

**成功那次的顺序是先临时开启经典配对，再重新扫描到键盘，最后让 Mac 和白色键盘使用同一个六位 PIN。** 工具负责 Mac 这一端，你只需要拨开关和输入数字。配对完成后，工具会恢复临时设置。

## 配对后，把功能键用起来

可选的 A1016 Keys 布局把 F1–F4 设为全选、复制、粘贴和区域截图到剪贴板，F5/F6 负责屏幕亮度，右上角 ⏏ 轻按即可播放或暂停。工具在本机编译，提供配对后的安装、验证和卸载命令。[完整键位表与安装说明](function-keys/README.md)

## 用小工具配对

1. 从 [GitHub Releases](https://github.com/Sunbelife/a1016-keyboard-macos/releases/latest) 下载单文件工具 `a1016-pair`。它是可直接阅读的 Python 3 脚本。需要 Python 3.9 或更新版本、Apple Command Line Tools（提供 `/usr/bin/python3`）和 blueutil。缺少 Command Line Tools 时可运行 `xcode-select --install`。已安装 Homebrew 的 Mac 可以运行 `brew install blueutil`。若 macOS 询问是否允许终端使用蓝牙，选「允许」。
2. 在终端进入下载目录，运行下面两行。将白键盘关掉再打开，绿灯闪烁时扫描。记下列表中属于这把键盘的蓝牙地址；如果附近有多把同名键盘，可对比开关前后的结果。

   ```sh
   cd ~/Downloads
   python3 ./a1016-pair scan
   ```

3. 运行下面的命令，按提示粘贴刚刚看到的地址。用当前登录用户运行。Mac 可能会弹出管理员授权框，用来临时打开系统的经典蓝牙配对选项。

   ```sh
   python3 ./a1016-pair pair
   ```

4. 看到 **SCAN NOW / 开始扫描**，把白键盘再关开一次。看到 **PAIR NOW / 现在输入**，立刻在**白键盘顶部数字行输入 `000000`（六个零），按一次 Return**。屏幕上可能没有 PIN 输入框。Mac 这一端的六位码由工具提交。
5. 看到 `paired=True  connected=True` 后，在文本框里用白键盘打几个字。之后想检查连接，运行 `python3 ./a1016-pair status`。

## 工具改了什么

工具只向你给出的地址发起配对。它临时将系统偏好域 `/Library/Preferences/com.apple.Bluetooth` 的 `ClassicPairingEnabled` 设为字符串 `1`，并通知蓝牙服务。正常完成、配对失败或终端退出时，辅助进程都会尝试恢复原值及类型；原先没有这个键，就把临时键移除。已经启用的值会保留。帮助进程有最长等待时间；如果整个 Mac 在配对中断电，恢复流程可能无法运行。日常配对流程无需重启蓝牙服务，也无需安装驱动。

如果在对照终端日志，成功那次包含以下两个 blueutil 调用。在临时设置生效后先运行 `blueutil --inquiry 10`，等目标地址出现在这次扫描里，再运行 `blueutil --pair <键盘地址> 000000`。尖括号部分换成实际地址。此前试过四个零；成功那次用的是六个。

## 如果连接失败

- **只能看到设备名。** 系统可能显示缓存条目。工具要在本轮经典蓝牙扫描中再次发现目标地址才会配对。
- **已经配对但未连接。** 工具会先试已有连接。若失败，可在「系统设置 → 蓝牙」中核对并忽略这把 A1016，再次运行 `pair`。工具不会自动删除配对记录。
- **提示 `0x02 (No Connection)` 或没有 PIN。** 先看工具有没有走到 **PAIR NOW**。在一次实测中，底层链路返回过 `0x04`（寻呼超时）和 `0x22`（链路管理协议响应超时）。这两次都发生在 PIN 之前。后来同一设备成功连接，因此单凭 “Unsupported legacy Q6 keyboard” 也无法判定键盘不受支持。[蓝牙控制器错误码](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/architecture%2C-mixing%2C-and-conventions/controller-error-codes.html)

## 安装 Codex skill

从同一个 [Release](https://github.com/Sunbelife/a1016-keyboard-macos/releases/latest) 下载并解压 `pair-a1016-keyboard.zip`。把解压出的整个 `pair-a1016-keyboard` 文件夹放到 `~/.agents/skills/`，然后在新的 Codex 对话中输入：

> 用 $pair-a1016-keyboard 帮我连接这把白色苹果键盘。

仓库中的 [SKILL.md](skills/pair-a1016-keyboard/SKILL.md) 和 [工具源码](skills/pair-a1016-keyboard/scripts/a1016-pair) 与对应版本的下载件一致。Release 附有 `SHA256SUMS`。下载全部工具后，在同一目录运行 `shasum -a 256 -c SHA256SUMS`。若只下载了配对工具，可运行 `shasum -a 256 a1016-pair pair-a1016-keyboard.zip`，对照这两个文件的校验值。

## 方法来源

感谢 blueutil 作者和分享实测过程的 A1016 用户。六个零的尝试来自一位在 macOS 27.2.1 上成功配对的用户；本项目把步骤做成了可恢复设置、可核对连接状态的工具。[blueutil](https://github.com/toy/blueutil) · [六位 PIN 的实测帖](https://www.reddit.com/r/VintageApple/comments/1t9g2l7/ive_had_this_gorgeous_a1016_wireless_keyboard_for/) · [blueutil 的 A1016 讨论](https://github.com/toy/blueutil/issues/71)
