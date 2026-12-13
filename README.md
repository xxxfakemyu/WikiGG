# WikiGG

把 wiki.gg 全家桶装进一个 iOS App。多站点切换、页面保活、收藏 + 离线 PDF、去横幅、桌面版排版，纯 WKWebView 容器，无第三方依赖。

## 功能

- **多站点切换**：底部圆点一键切换，每个站点独立保留浏览位置和前进后退栈
- **站点管理**：`＋` 添加任意 `xxx.wiki.gg` 子站，左滑删除，编辑模式拖动排序
- **站内搜索**：顶部放大镜直接调各站 `Special:Search`，另带随机页面 / 全部页面入口
- **收藏与历史**：本地持久化，可跳转、可删除，历史自动去重、上限 300 条
- **离线 PDF**：任意页面「存为 PDF」，落到 App 沙盒，之后从收藏左滑用 QuickLook 打开
- **净页**：JS 注入隐藏 wiki.gg 顶部横幅、广告位、Fan Content Policy 提示
- **浏览体验**：下拉刷新、侧滑返回、`_blank` 内联打开、外链跳 Safari、图片长按分享/保存
- **深色模式**：跟随系统
- **Cloudflare 兼容**：默认完整 Safari UA；验证页/加载失败有浮层提示，可重试、跳 Safari、复制链接
- **网络诊断**：设置里一键测所有站点的 HTTP 状态，区分「Cloudflare 验证」和「超时/不通」
- **本地字体**：内置 Nunito / Open Sans / Rubik / 思源黑体 / 思源宋体（GB2312 子集，4.3MB），base64 内联注入，站点不再去 Google Fonts 拉
- **记住位置**：每个站点记住最后停留的地址，冷启动回到原处（含 /zh 中文路径），站点可设默认起始路径
- **字体方案**：跟随站点 / 思源黑体 / 思源宋体 / 系统苹方，标题与正文可分开设，字号 85%–125%
- **自定义字体**：文件 App 导入 ttf / otf / woff / woff2，出现在字体列表里

## 编译（无需 Mac）

1. 推到 GitHub（仓库已含 `.github/workflows/build.yml`）
2. 打开 Actions → `build-ipa` → Run workflow
3. 等 3–5 分钟，下载 artifact `WikiGG-unsigned-ipa`
4. 解压得到 `WikiGG.ipa`，用全能签侧载

工作流在 `macos-15` runner 上用 XcodeGen 生成工程，`xcodebuild -sdk iphoneos` 出未签名包，再打包成 `Payload/WikiGG.ipa`。

## 本地开发

```bash
brew install xcodegen
xcodegen generate
open WikiGG.xcodeproj
```

改 Bundle ID：`project.yml` 里 `PRODUCT_BUNDLE_IDENTIFIER`。

## 结构

```
Sources/
  WikiGGApp.swift      入口
  Models.swift         Site / 收藏 / 历史 / 设置
  Store.swift          持久化
  PageController.swift WKWebView 会话（导航、JS 注入、PDF 导出）
  WebEngine.swift      多站点会话池
  RootView.swift       顶栏 / 底栏 / 页面栈
  SitesView.swift      站点管理 + 添加编辑
  LibraryView.swift    收藏与历史
  SearchAndShare.swift 搜索面板、分享、PDF 预览
  SettingsView.swift   设置
  Fonts.swift          字体目录 / 本地字体协议 / CSS 注入
  FontSettingsView.swift 字体设置页
  DiagnosticsView.swift 网络诊断
Resources/Fonts/       内置 woff2（可变字体，中文为 GB2312 子集）
tools/make_icon.py     图标生成（Pillow，纯代码）
tools/make_fonts.sh    字体下载与子集化脚本
```
