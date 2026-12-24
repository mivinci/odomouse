# Odomouse

**今天你的鼠标跑了多远？**

<img src="docs/odomouse-screenshot.png" alt="Odomouse 菜单栏统计面板" width="280">

## 下载

需要 macOS 13 或更新版本。在 [GitHub Releases](https://github.com/mivinci/odomouse/releases) 下载 `Odomouse-macos.zip`。

## 本地构建

需要包含 macOS 26 SDK 或更新版本的 Xcode。

```sh
./build-app.sh
open Odomouse.app
```

运行 `swift test` 执行测试。发版时更新 [Version.txt](Sources/Odomouse/Resources/Version.txt)，再推送对应的 `v` 标签。

## 许可证

[MIT](LICENSE)
