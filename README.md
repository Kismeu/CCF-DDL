<p align="center">
  <img src="docs/images/app-icon.png" width="92" alt="会议投稿倒计时应用图标">
</p>

<h1 align="center">会议投稿倒计时 · CCF Countdown</h1>

<p align="center">
  在 Mac 桌面跟踪 CCF A 类会议，按方向挑选其他会议和期刊，安排自己的投稿计划。
</p>
<p align="center">
  <a href="https://github.com/Kismeu/CCF-Countdown/raw/refs/heads/downloads/v3.1/CCF-Countdown-v3.1-macOS-arm64.zip"><strong>下载 v3.1</strong></a>
  · <a href="https://github.com/Kismeu/CCF-Countdown/releases/tag/v3.1">版本说明</a>
  · <a href="#桌面卡片">桌面卡片</a>
  · <a href="#从源码构建">从源码构建</a>
</p>

<p align="center">
  <img src="docs/images/home.png" width="336" alt="主窗口按最近截止时间排序，右上角可勾选桌面卡片">
  &nbsp;
  <img src="docs/images/conferences.png" width="405" alt="在会议目录中同时勾选多个等级和研究方向">
</p>

## 快速开始

**Apple 芯片 Mac（arm64） · macOS 14 或更高版本**。应用使用 SwiftUI 和 AppKit 开发，内置可离线检索的会议和期刊目录。

1. [下载应用 ZIP](https://github.com/Kismeu/CCF-Countdown/raw/refs/heads/downloads/v3.1/CCF-Countdown-v3.1-macOS-arm64.zip)，或从[下载目录](https://github.com/Kismeu/CCF-Countdown/tree/downloads/v3.1)获取 `CCF-Countdown-v3.1-macOS-arm64.zip`。
2. 解压后将 `CCF会议倒计时.app` 拖到「应用程序」文件夹。升级前先退出旧版。
3. 打开应用。主页默认跟踪 10 个方向的全部 CCF A 类会议，按截止时间排序。想查看桌面小卡片，勾选窗口右上角的 **桌面卡片**。

发行包采用本地签名，未经 Apple 开发者公证。若 macOS 提示无法验证开发者，可按下方说明从源码构建。要核对安装包，请将 [SHA256SUMS.txt](https://github.com/Kismeu/CCF-Countdown/raw/refs/heads/downloads/v3.1/SHA256SUMS.txt) 与 ZIP 放在同一目录，运行 `shasum -a 256 -c SHA256SUMS.txt`。

## A 类会议与每周更新

- **默认收录全部 A 会。** v3.1 内置目录包含 58 个 A 类会议系列。一次会议可能有摘要、全文或多轮投稿，因此主页的条目数可能多于会议数。「全部」视图末尾的「待公布」列出暂无未来投稿日期的会议，发布新日期后自动跟进。
- **每 7 天同步一次。** 应用运行时检查更新。若更新时应用已退出，下次启动会补查。按 ⌘R 可随时更新，网络失败时沿用本地数据。剩余时间在本机每分钟刷新，临近截止时会显示小时和分钟。
- **删除整场会议。** 在主页点「… → 删除某会议并停止更新」，或在「管理 → A 类会议」取消勾选。该会议所有轮次都会移出主页，后续延期、换届和自动同步都不会恢复它。勾选「已删除」可查看并重新订阅。
- **单独移除一个节点。** 在「…」中选「仅移除此截止时间」，其他轮次与后续届次仍会跟踪。需要时可以在「添加」中重新选择，或在「管理」中恢复隐藏项。
- **调整订阅范围。** 在「管理 → A 类会议」直接勾选方向、摘要和全文。关闭「启用」只保留手动添加的内容。主页可切换未来三个月、未来半年或全部，也可用放大镜搜索当前清单。

<p align="center">
  <img src="docs/images/subscriptions.png" width="360" alt="A 类会议管理，按方向、简称和订阅状态查找会议">
</p>

## 桌面卡片

<p align="center">
  <img src="docs/images/card-small.png" width="175" alt="小号卡片突出最近一个截止时间">
  &nbsp;
  <img src="docs/images/card-medium.png" width="353" alt="中号卡片显示最近三项投稿">
</p>

在主窗口勾选「桌面卡片」，拖动卡片标题放到合适的位置。进入 **管理 → 桌面卡片** 可预览小、中、大三种尺寸，分别显示最近的 1、3、6 项。勾选「锁定位置」可以避免误拖。需要移动时取消勾选即可。

选「仅显示卡片」会最小化普通窗口。点击卡片条目可以回到主页。卡片位于桌面层，普通窗口会覆盖它，切换到其他应用的全屏空间时它会留在原桌面。

卡片由应用在运行时显示，入口在应用内。它不会出现在 macOS 的「编辑小组件」图库中。关闭主窗口或按 ⌘Q 会同时关闭卡片。重新启动后会恢复已保存的显示状态、位置和尺寸。

## 检索和添加

| 想做的事 | 操作 |
| --- | --- |
| 同时筛选多个方向 | 点击「添加」，直接勾选 CCF 等级和研究方向。同一组中匹配任一项即可，不勾选表示不限。会议和期刊分别记住上次的选择。 |
| 选择某轮投稿 | 搜索简称、全称或届次，例如 `SIGMOD 2028`。点「全部 N 项」展开后，分别选择摘要、全文或 ARR 投稿。 |
| 关注尚未发布日程的会议 | 点击「关注」，主页会标记为待公布。收到数据源的新日期后会跟进最近的投稿节点。 |
| 设置期刊目标 | 在「期刊」搜索 `TPAMI` 并添加，再在主页点「设目标」。自定日期标记为「个人目标」，可随时修改或清除。 |
| 记录任务或备忘 | 在「自定义」中填写标题、时间、备注和链接。关闭「设置截止时间」可作为常驻备注。 |
| 管理手动选择 | 在「管理 → 我的内容」中查看、编辑或移除手动添加的会议、期刊和个人事项。 |

<details>
<summary>查看多轮投稿和期刊筛选截图</summary>

<p align="center">
  <img src="docs/images/rounds.png" width="373" alt="多轮会议的各个投稿日期">
  &nbsp;
  <img src="docs/images/journals.png" width="373" alt="期刊目录多方向筛选">
</p>

</details>

## 窗口和快捷键

拖动主窗口和「添加」窗口的标题或标题旁的空白区域即可移动。拖动边缘或角可以调整大小，应用会分别记住两个窗口的位置和尺寸。窗口变大时留白、行距和可见行数随之调整，文字保持原字号。

| 快捷键 | 功能 |
| --- | --- |
| ⌘+ / ⌘− / ⌘0 | 放大当前窗口、缩小当前窗口、恢复默认尺寸 |
| ⇧⌘D | 显示或移除桌面卡片 |
| ⌘N / ⌘F | 打开会议目录或聚焦目录搜索框 |
| ⌘J / ⇧⌘N | 打开期刊目录或自定义表单 |
| ⌘, | 打开或关闭管理页 |
| ⌘R | 立即更新会议数据 |
| ⌘M / ⌘H | 最小化或隐藏，可从 Dock 恢复 |
| ⌘W / ⌘Q | 关闭当前窗口或退出应用。关闭主窗口后应用退出 |

## 数据来源与本地存储

会议日期来自 [CCFDDL](https://ccfddl.com/) 的[公共目录](https://ccfddl.com/conference/allconf.json)。应用读取整份公共目录，在本机处理筛选、订阅和删除。已删除的会议仍可在公共目录里检索，不会自动加入主页或桌面卡片。检索词、个人选择和备注不会随更新上传。**提交前请核对会议官网，尤其是摘要注册要求和延期公告。**

根据[中国计算机学会推荐国际学术会议和期刊目录](https://www.ccf.org.cn/Academic_Evaluation/By_category/)第七版及 CCFDDL 的补充会议资料，随附快照整理了 441 个会议条目、291 种去重后的期刊。期刊目录不包含具体专刊的征稿截止日。第三方来源和许可见 [DataSources.txt](Resources/DataSources.txt)。

日期可按北京、纽约、美国太平洋时间、AoE、UTC 或系统时区显示。切换显示时区只换算同一个截止时刻。鼠标悬停可查看精确到秒的时间与原始时区。

个人文件位于 `~/Library/Application Support/CCFCountdown/`。

| 文件 | 用途 |
| --- | --- |
| `contents-v3.json` | 手动选择、期刊目标、自定义任务、自动订阅和已删除会议。首次修改时创建，备份时请保留 |
| `catalog-v3.json` | 会议目录缓存。离线或更新失败时优先读取缓存，然后回退到内置快照 |
| `contents-v2.json`、`feed.json` | 旧版数据，升级时保留 |

窗口布局、桌面卡片状态、目录筛选和时区保存在本机应用偏好中。首次升级到 v3.1 默认打开「全部」范围，之后记住手动选择的时间范围。

## 从源码构建

需要 Xcode Command Line Tools，项目使用 Swift 6.2 验证过，无第三方运行库依赖。尚未安装工具链时，可在终端运行 `xcode-select --install`。

```sh
git clone https://github.com/Kismeu/CCF-Countdown.git
cd CCF-Countdown
./build.sh
open "build/CCF会议倒计时.app"
```

构建脚本会生成图标、编译 Swift 源码、复制离线目录并完成本地签名与校验，输出位于 `build/`。它不会覆盖已安装的应用。

### 运行测试

```sh
./test.sh             # 日期解析、倒计时、时区换算、存储和旧版兼容性
./check-catalog.sh    # 多选、每周更新、退订、换届和重启
./check-feed.sh       # 联网刷新、缓存和离线回退
```

以下测试需要登录 Mac 桌面，会临时显示独立的测试窗口。测试使用单独的偏好与数据目录。

```sh
./test.sh --windows   # 勾选、搜索、拖动、调整大小、桌面卡片与退出
./check-spaces.sh     # 短暂进入并退出全屏，验证窗口和卡片留在原桌面
```
