<p align="center">
  <img src="docs/images/app-icon.png" width="96" alt="会议投稿倒计时应用图标">
</p>

<h1 align="center">会议投稿倒计时 · CCF Countdown</h1>

<p align="center">
  在 Mac 上查找会议和期刊，把想跟进的投稿日期放到同一张清单里。
</p>
<p align="center">
  <a href="https://github.com/Kismeu/CCF-Countdown/raw/refs/heads/downloads/v3.0/CCF-Countdown-v3.0-macOS-arm64.zip"><strong>下载 v3.0</strong></a>
  · <a href="https://github.com/Kismeu/CCF-Countdown/releases/tag/v3.0">版本说明</a>
  · <a href="#从源码构建">从源码构建</a>
  · <a href="#快捷键">快捷键</a>
</p>

<p align="center">
  <img src="docs/images/home.png" width="327" alt="主页按截止时间排列个人投稿目标、会议摘要与全文截止日期">
  &nbsp;
  <img src="docs/images/conferences.png" width="411" alt="会议目录按 CCF B 类、人工智能和有截止日期筛选，可分别选择摘要和全文">
</p>

## 快速开始

适用于 **Apple 芯片 Mac（arm64），macOS 14 或更高版本**。应用使用 SwiftUI 和 AppKit 开发，无需账号即可检索本地目录。

1. [下载 Apple 芯片版应用](https://github.com/Kismeu/CCF-Countdown/raw/refs/heads/downloads/v3.0/CCF-Countdown-v3.0-macOS-arm64.zip)，或在[下载目录](https://github.com/Kismeu/CCF-Countdown/tree/downloads/v3.0)中选择 `CCF-Countdown-v3.0-macOS-arm64.zip`。
2. 解压并将 `CCF会议倒计时.app` 拖到「应用程序」文件夹，双击打开。
3. 点击 **添加 → 会议**，搜索 `IJCAI`。在「摘要截止」或「全文截止」旁点 **＋ 添加**，选好后点 **完成**。无需打开浏览器。

发行包采用本地签名，未经过 Apple 开发者公证。若 macOS 提示无法验证开发者，可以按下方步骤从源码构建。如需校验，请将 [SHA256SUMS.txt](https://github.com/Kismeu/CCF-Countdown/raw/refs/heads/downloads/v3.0/SHA256SUMS.txt) 与安装包放在同一目录，运行 `shasum -a 256 -c SHA256SUMS.txt` 核对下载包。

## 如何跟踪投稿

| 想做的事 | 操作 |
| --- | --- |
| 找一个会议 | 按简称、全称、关键词或届次搜索，也可按 CCF 等级、研究方向及截止状态筛选。 |
| 只看某一轮 | 搜索 `SIGMOD 2028`，点击「全部 N 项」展开各轮次，再分别选择该轮的摘要或全文。 |
| 关注尚未公布日期的会议 | 点击「关注」，主页会标记「待公布」。数据源收录新日期后，应用会跟进最近的投稿节点。 |
| 为期刊安排投稿日期 | 在「期刊」搜索 `TPAMI` 并添加，回到主页点击「设目标」。自行设定的日期标为「个人目标」，可以修改或清除。 |
| 记录个人任务 | 在「自定义」中填写标题、时间、备注或链接。关闭「设置截止时间」会把它作为常驻备注放在列表顶部。 |
| 只看自己选的条目 | 在「管理」中关闭默认的「CCF A · 人工智能」自动订阅。手动添加的会议、期刊和任务都会保留。 |
| 移除或重新加入 | 点击主页的「… → 从主页移除」，或在目录中再次点击「已添加」。之后可以重新搜索并添加。 |

<details>
<summary>查看多轮投稿和期刊检索截图</summary>

<p align="center">
  <img src="docs/images/rounds.png" width="374" alt="展开 SIGMOD 的四轮投稿日期，逐项选择摘要或全文">
  &nbsp;
  <img src="docs/images/journals.png" width="374" alt="人工智能方向的 CCF A 类期刊检索结果">
</p>

</details>

### 时间和显示

- **时区**可选北京时间、纽约时间、太平洋时间、AoE、UTC 或系统时区。主页切换时区时，同一截止时刻会换算到新时区。悬停可查看精确到秒的时间与原始时区。
- **日期范围**可选未来三个月、未来半年或全部。新增日期超出当前范围时，应用会切换到「全部」。剩余天数向上取整，不足一天时显示小时和分钟。
- **白色主窗口**支持拖动、调整大小和最小化，不会置顶或跟随其他应用进入全屏。点击主窗口红色按钮即退出，退出后不会在后台刷新。

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| ⌘N / ⌘F | 打开会议目录。在目录内按 ⌘F 可重新聚焦搜索框 |
| ⌘J | 打开期刊目录 |
| ⇧⌘N | 添加自定义内容 |
| ⌘, | 打开或关闭管理页 |
| ⌘R | 立即更新会议日期 |
| ⌘M / ⌘H | 最小化或隐藏，可从 Dock 恢复 |
| ⌘W / ⌘Q | 关闭当前表单或窗口 / 退出应用 |

## 数据来源与本地存储

会议日期来自 [CCFDDL](https://ccfddl.com/) 的[公开数据](https://ccfddl.com/conference/allconf.json)。应用跟踪摘要和全文投稿节点，包括 ARR 投稿。启用自动订阅或选中会议后，应用在运行期间每天检查更新，也可以手动刷新。离线时优先读取上次缓存，再回退到内置快照。**正式投稿前请核对会议官网，尤其是摘要注册要求和延期公告。**

会议与期刊名称、等级及研究方向参考 [中国计算机学会推荐国际学术会议和期刊目录](https://www.ccf.org.cn/Academic_Evaluation/By_category/) 第七版。v3.0 的内置目录共 **441 个会议条目、291 种期刊**，含 CCFDDL 补充会议，并非每个条目都有未来的截止日期。期刊目录不提供专刊征稿时间。第三方数据来源与许可见 [DataSources.txt](Resources/DataSources.txt)。

搜索和筛选在本机完成，检索词、个人目标及备注不会随日历更新上传。个人文件位于 `~/Library/Application Support/CCFCountdown/`。

| 文件 | 用途 |
| --- | --- |
| `contents-v3.json` | 自选会议、期刊、目标日期、备注及显示设置。首次修改时创建，备份时请保留该文件 |
| `catalog-v3.json` | 从 CCFDDL 更新的会议目录缓存 |
| `contents-v2.json`、`feed.json` | 旧版数据。升级时保留原文件，尚无新版内容文件时可读取旧版选择 |

## 从源码构建

需要 Xcode Command Line Tools，项目使用 Swift 6.2 验证过，无第三方运行库依赖。尚未安装工具链时，可先在终端运行 `xcode-select --install`。

```sh
git clone https://github.com/Kismeu/CCF-Countdown.git
cd CCF-Countdown
./build.sh
open "build/CCF会议倒计时.app"
```

构建脚本会生成图标、编译 Swift 源码、复制离线目录并完成本地签名和校验。构建结果位于 `build/`，不会覆盖已经安装的应用。

### 运行测试

```sh
./test.sh             # 日期解析、时区换算、倒计时、存储和旧版兼容性
./check-catalog.sh    # 目录检索、筛选、去重、添加、移除和日期更新
./check-feed.sh       # 联网刷新、缓存和离线回退
```

需要验证界面时，在已登录的 Mac 桌面运行以下命令。测试使用独立数据，期间会临时显示测试窗口。

```sh
./test.sh --windows   # 窗口、中文输入、交互、快捷键和退出
./check-spaces.sh     # 短暂进入并退出全屏，检查倒计时是否留在原桌面
```
