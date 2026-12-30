# Sparkle 2.11.2

This directory contains the unmodified **Sparkle.framework** from the [official Sparkle 2.11.2 distribution](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.2). It is archived as a single file so a source ZIP or Git checkout can reconstruct framework links and executable permissions before signing the app. The project uses the standard updater and installer. The framework and its components are covered by [Sparkle-LICENSE.txt](Sparkle-LICENSE.txt).

The original upstream asset is `Sparkle-2.11.2.tar.xz`. Its published SHA-256 is `5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528`. This project's smaller repack contains only the framework. Its checksum is recorded in `SHA256SUMS` and checked during every build. Reproduce the payload with the commands below from the project root after downloading the official archive.

```sh
echo '5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528  Sparkle-2.11.2.tar.xz' | shasum -a 256 -c -
mkdir -p build/Dependencies/Sparkle-2.11.2
tar -xJf Sparkle-2.11.2.tar.xz -C build/Dependencies/Sparkle-2.11.2
codesign --verify --deep --strict build/Dependencies/Sparkle-2.11.2/Sparkle.framework
COPYFILE_DISABLE=1 /usr/bin/tar --no-xattrs --no-acls --no-mac-metadata -cJf build/Sparkle-runtime.tar.xz -C build/Dependencies/Sparkle-2.11.2 Sparkle.framework
```

Archive metadata may differ across platforms. Use `mtree` as in [package-update.sh](../package-update.sh) to compare file contents, modes and symbolic links, then validate both framework signatures. The upstream release-signing tools are needed only to publish updates. They are not included in the runtime or this repository.
