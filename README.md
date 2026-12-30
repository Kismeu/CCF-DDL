# 会议投稿倒计时 · macOS 安装包

[查看源码和使用说明](https://github.com/Kismeu/CCF-DDL/tree/main#readme) · [版本记录](https://github.com/Kismeu/CCF-DDL/releases)

| 版本 | 适用设备 | 下载 | 校验 |
| --- | --- | --- | --- |
| [v3.2](https://github.com/Kismeu/CCF-DDL/releases/tag/v3.2) | Apple 芯片，macOS 14 或更新版本 | [下载应用 ZIP](https://github.com/Kismeu/CCF-DDL/raw/refs/heads/downloads/v3.2/CCF-Countdown-v3.2-macOS-arm64.zip) | [SHA256SUMS.txt](v3.2/SHA256SUMS.txt) |
| [v3.1.2](https://github.com/Kismeu/CCF-DDL/releases/tag/v3.1.2) | Apple 芯片，macOS 14 或更新版本 | [下载应用 ZIP](https://github.com/Kismeu/CCF-DDL/raw/refs/heads/downloads/v3.1.2/CCF-Countdown-v3.1.2-macOS-arm64.zip) | [SHA256SUMS.txt](v3.1.2/SHA256SUMS.txt) |
| [v3.1.1](https://github.com/Kismeu/CCF-DDL/releases/tag/v3.1.1) | Apple 芯片，macOS 14 或更新版本 | [下载应用 ZIP](https://github.com/Kismeu/CCF-DDL/raw/refs/heads/downloads/v3.1.1/CCF-Countdown-v3.1.1-macOS-arm64.zip) | [SHA256SUMS.txt](v3.1.1/SHA256SUMS.txt) |
| [v3.1](https://github.com/Kismeu/CCF-DDL/releases/tag/v3.1) | Apple 芯片，macOS 14 或更新版本 | [下载应用 ZIP](https://github.com/Kismeu/CCF-DDL/raw/refs/heads/downloads/v3.1/CCF-Countdown-v3.1-macOS-arm64.zip) | [SHA256SUMS.txt](v3.1/SHA256SUMS.txt) |
| [v3.0](https://github.com/Kismeu/CCF-DDL/releases/tag/v3.0) | Apple 芯片，macOS 14 或更新版本 | [下载应用 ZIP](https://github.com/Kismeu/CCF-DDL/raw/refs/heads/downloads/v3.0/CCF-Countdown-v3.0-macOS-arm64.zip) | [SHA256SUMS.txt](v3.0/SHA256SUMS.txt) |

从 v3.2 起，应用会在启动时和持续运行期间每天检查[签名更新列表](appcast.xml)。有新版本时会显示提醒，确认后才下载。较早版本需要手动升级一次。

解压后将「CCF会议倒计时.app」拖到「应用程序」文件夹即可。此版本使用本地签名，未经过 Apple 开发者公证。也可以[从源码构建](https://github.com/Kismeu/CCF-DDL/tree/main#从源码构建)。

安装包与校验文件放在同一目录后，运行以下命令可以核对文件。

```sh
shasum -a 256 -c SHA256SUMS.txt
```
