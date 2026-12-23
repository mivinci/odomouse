# Odomouse

**今天你的鼠标跑了多远？**


<img src="docs/odomouse-screenshot.png" alt="Odomouse 菜单栏统计面板" width="280">

## 打开菜单栏看看

- 点开菜单栏图标，按「日／周／月／年」查看里程和点击数。想看看昨天跑了多少，点仪表盘旁的箭头。
- 日视图以所选日期前最多 7 天的日均里程为参考，达到日均时绿弧填满。周、月、年视图显示所选周期占累计里程的比例。读数满 1,000 米就自动切换成千米。
- 想暂停计数时，打开「⋯」菜单。准备好后，随时继续。

界面支持简体中文和英文，跟随 macOS 的应用语言偏好。

## 里程怎么算

Odomouse 根据光标的屏幕轨迹和显示器尺寸估算里程，鼠标、触控板的移动和拖动都会计入。接了多台显示器时，各屏按自己的尺寸换算。应用只在本机保存按日及累计的统计汇总。

## 在 Mac 上跑起来

最低部署目标为 macOS 13。macOS 26 及以上使用原生 Liquid Glass，更早的版本使用系统弹出面板材质。编译需要包含 macOS 26 SDK 或更新版本的 Xcode，打包流程已在 Xcode 27.1 上验证。[Xcode SDK 要求](https://developer.apple.com/xcode/system-requirements)

在仓库目录执行以下命令。

```sh
./build-app.sh
open Odomouse.app
```

脚本会生成当前构建机架构的 `Odomouse.app`，并进行本地临时签名。打开后，在菜单栏找 Odomouse 图标。

## 开发

项目使用 SwiftUI、AppKit 和 Swift Package Manager，无第三方依赖。用 Xcode 打开 `Package.swift`，选择 `Odomouse` scheme 即可运行。终端也可以直接跑测试。

```sh
swift test
```

发版时更新 [Version.txt](Sources/Odomouse/Resources/Version.txt)。`26.1223.1` 表示 2026 年 12 月 23 日第 1 版。同一天的下一版递增末位，换日从 `1` 开始。

推送与版本号对应的 Git 标签，例如 `v26.1223.1`。GitHub Actions 会跑测试、打包，并将 `Odomouse-macos.zip` 上传到该版本的 GitHub Release。

## 许可证

Odomouse 采用 [MIT 许可证](LICENSE)。
