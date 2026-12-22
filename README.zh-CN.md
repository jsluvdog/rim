<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Rim 图标">
</p>

<h1 align="center">Rim：Mac 触控板边缘手势</h1>

<p align="center">免费开源的菜单栏应用，用 MacBook 触控板边缘调节音量、亮度和播放进度。</p>

<p align="center">
  <a href="https://github.com/jsluvdog/rim/releases/latest/download/Rim.zip"><strong>下载</strong></a> ·
  <a href="https://jsluvdog.github.io/rim/">网站</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="docs/popup.png" width="340" alt="Rim 菜单栏弹窗，包含亮度、音量、灵敏度和边缘宽度滑块">
</p>

用一根手指沿触控板右边缘滑动调音量，沿左边缘滑动调亮度，屏幕上会显示 macOS 原生的音量条和亮度条，每 3% 有一次震动反馈。沿底边滑动可以拖动歌曲或视频的进度，双击角落切歌，三指轻点暂停。

## 为什么选 Rim

- **手感出色**：滑动就像在拧一个真实的旋钮，每 3% 有一下清脆的 Force Touch 震动，力度由你定。滑动时指针不动，手掌和三指拖动会被忽略，只在你想用的时候响应。
- **免费开源**：没有收费、试用期、账号或激活码，代码使用 MIT 许可。
- **三指轻点可以自选动作**：播放/暂停、上一首、下一首、静音、麦克风静音、切换音频输出、夜览、隐藏当前应用或锁屏。
- **震动可以逐项设置**：强度从 10% 到 200%，每条边、每个角和三指轻点都能单独开关。
- **直接调节播放进度**：直接设置正在播放的应用的进度，在后台也可以，不靠模拟方向键。进度跟手指等比例走，滑半条边大约走一半；快滑走得更远，慢滑更精细；滑动时自动静音，避免杂音。
- **不只是音量和亮度**：任意一条边还可以调键盘背光、夜览色温，或者切换扬声器和麦克风。
- **不给辅助功能权限也能用**：授权后会显示原生音量条和亮度条；不授权，滑动仍然可以调节。
- **保护隐私**：没有统计分析，没有第三方依赖。只会每天联网查一次有没有新版本，可以在 **Preferences → Updates** 里关掉。

## 默认手势

| 手势 | 动作 |
| --- | --- |
| 左边缘滑动 | 屏幕亮度 |
| 右边缘滑动 | 音量 |
| 底边滑动 | 播放进度 |
| 双击左上角 | 上一首 |
| 双击右上角 | 下一首 |
| 双击左下角 | 静音 |
| 双击右下角 | 锁屏 |
| 三指轻点 | 播放/暂停 |
| <kbd>⌃</kbd><kbd>⌥</kbd><kbd>R</kbd> | 打开 Rim |

都可以在偏好设置（Preferences）里修改。和 Slidr、EdgeBar、MacFader 的对比见[英文版](README.md#compared-with-other-trackpad-edge-apps)。

## 安装

需要 macOS 14 或更新版本，以及搭载 Apple 芯片的 Mac。应用界面目前只有英文。

1. 下载 [Rim.zip](https://github.com/jsluvdog/rim/releases/latest/download/Rim.zip)，双击解压。
2. 把 **Rim** 拖到"应用程序"文件夹，然后打开。
3. Rim 没有经过 Apple 公证，所以第一次打开会被 macOS 拦住。点**完成**，进入**系统设置 → 隐私与安全性**，往下滚动，点**仍要打开**。
4. 在**系统设置 → 隐私与安全性 → 辅助功能**里打开 **Rim**，然后退出并重新打开 Rim。

有新版本时，菜单栏图标里会出现一个小点，菜单里会显示 **Download** 按钮。下载后先退出 Rim，再替换"应用程序"里的旧版，设置会保留。

## 许可

[MIT](LICENSE)
