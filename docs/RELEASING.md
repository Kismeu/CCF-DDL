# 发布 macOS 更新

应用从 [`downloads` 分支的 appcast.xml](https://raw.githubusercontent.com/Kismeu/CCF-DDL/downloads/appcast.xml) 获取正式版本。源码、标签和 GitHub Release 用于查阅和手动下载。应用只接受本项目在指定分支发布的已签名安装包。

## 准备环境

- 使用 Apple 芯片 Mac 和 Xcode Command Line Tools。
- 按 [Vendor/README.md](../Vendor/README.md) 下载并验证官方 Sparkle 2.11.2 完整发行包，解压至 `build/Dependencies/Sparkle-2.11.2`。已有同版工具时可将 `SPARKLE_BIN` 指向它的 `bin` 目录。
- 发布机的登录钥匙串需要已有的 Sparkle 签名密钥，账户为 `com.kismet.ccfcountdown.sparkle`。运行 `package-update.sh` 时会核对公钥与 `Resources/Info.plist` 的 `SUPublicEDKey`。普通构建和验证不需要私钥。
- 请为签名密钥保留加密的离线备份。不要把私钥复制到仓库、日志、命令参数或上传到 GitHub。更换发布机时应安全迁移原密钥。若原密钥丢失，已安装的客户端将无法验证用新密钥签发的版本，需要手动分发过渡版。

Sparkle 更新签名用来验证版本列表和 ZIP 的来源。当前发行包使用本地应用签名，尚未经过 Apple 开发者公证。

## 构建和测试

1. 在 [Resources/Info.plist](../Resources/Info.plist) 更新 `CFBundleShortVersionString`，例如 `3.2.1`。将 `CFBundleVersion` 递增到严格大于上次发布的整数。Sparkle 用后者判断新旧。
2. 新建 `ReleaseNotes/v版本号.txt`，以 UTF-8 纯文本说明变化。同步更新 README 的下载链接和截图。
3. 确认当前分支为 `main`，运行下列命令。窗口测试需要登录桌面，请依次运行。

```sh
./build.sh
./test.sh --windows
./check-desktop.sh
./check-catalog.sh
./check-feed.sh
./package-update.sh
./check-update.sh
```

打包脚本会检查本地签名，用 `ditto` 保留框架链接，试解压后逐项比较文件、链接和权限，最后依次签名 ZIP 与 XML。脚本不会创建密钥或推送文件。私钥只由本机 Sparkle 签名工具读取。

## 发布

1. 检查源码变更，提交到 `main`，给相同提交创建对应版本的 Git 标签。在 `downloads` 分支的独立工作区操作安装包，避免切换分支时混入本地文件。
2. 将 `build/publish/v版本号/` 整个目录和 `build/publish/appcast.xml` 复制到 `downloads` 根目录，更新下载目录的 README。保留历史版本的文件。**将新目录和 XML 放在同一个提交中推送。** 不要在签名后编辑、格式化或转换 XML 换行，也不要重新压缩 ZIP。
3. 在 GitHub 上基于同一标签创建正式 Release，链接到对应版本的 ZIP 和校验文件。检查下载链接和版本说明。
4. 在刚发布的源码版本中运行 `./check-update.sh --online`。脚本通过 macOS 网络接口读取公开的更新列表和 ZIP，校验两份签名、版本、文件大小、应用标识和包内签名，不会运行下载的程序。比对输出的 SHA-256 与下载目录里的 `SHA256SUMS.txt`。
5. 用上一版应用检查更新，确认可见新版本并在同意后安装。新版再次检查时应显示已是最新版本。

如发现问题，先让 `downloads/appcast.xml` 回到上一份已验证的签名文件，以停止继续分发问题版本。修复时使用更大的构建号和新的版本目录，已经安装的客户端不会自动降级。

## 维护自己的分支

这个仓库指向 Kismeu 的正式更新渠道。独立发行时请一并更换应用标识、更新公钥、钥匙串账户、更新地址和下载地址校验，并同步修改打包及验证工具。切勿让用户误把不同发布者的版本视为同一个更新渠道。
