# 开发与验证

本项目为 macOS 12+ 的 Swift Package，界面使用 SwiftUI 和 AppKit。`Package.swift` 的工具版本要求为 Swift 5.7，请使用支持该版本的 Xcode 或 Command Line Tools。发布时记录构建所用的 Swift 和 Xcode 版本。

## 准备开发机

- 安装 Xcode Command Line Tools，并确认 `xcrun --find swift` 与 `swift --version` 可运行。
- 源码启动：`./启动澄闻.command`。脚本通过 `swift build --show-bin-path` 找到当前工具链的实际输出，不依赖特定 Xcode 构建目录。
- 完整媒体测试和 DMG 的安装副本检查需要同一安装目录中的 FFmpeg/FFprobe，见[音频工具安装](AUDIO_TOOLS.md)。例如通过已安装的 Homebrew 执行 `brew install ffmpeg`，并将其 bin 目录加入 PATH。
- 宿主脚本要求 Python 3.9+。安装 [uv](https://docs.astral.sh/uv/getting-started/installation/)；验证脚本用隔离 Python 3.12.13 和 `dev-requirements.txt` 中的 pytest，打包工具版本另见 `macos/build-requirements.txt`。首次准备需要网络；这些工具不会进入 App。
- 双架构安装副本执行检查需要可运行目标 CPU 的主机；Apple Silicon 测试 Intel 包时需要已安装 Rosetta。交叉编译、Rosetta 与物理 Intel 验收分别记录。

## 一次完整验证

从项目根目录执行：

```sh
python3 scripts/validate.py --preflight
python3 scripts/validate.py
```

预检不构建、不安装依赖、不访问音乐账号。完整命令按顺序检查自身及第三方许可证、公开文件白名单与版本一致性，执行宿主故障测试和 Swift 测试，编译 arm64/x86_64 Release，并将公开源码包提取到随机临时路径、用独立构建缓存重新编译。`--skip-native-builds` 仅用于明确跳过两个 Release 编译的快速验证；不等于完整发行门禁。

单独排查时：

```sh
swift test --scratch-path .build-native-validation
PYTHONDONTWRITEBYTECODE=1 uv run --isolated --no-project --python 3.12.13 \
  --with-requirements dev-requirements.txt python -m pytest -q -p no:cacheprovider Tests/test_packaging.py
python3 scripts/verify_public_source.py
```

原生窗口测试使用合成数据和隔离存储，部分用例需要 macOS 窗口服务；不用真实会员账号、浏览器会话或私有音乐验证。测试失败保留失败证据并修复，不删除断言来获得通过。真实平台可用性、会员授权与 macOS 12/物理 Intel 需要另做获授权的人工验证。

### Rosetta 界面回归

在 Apple Silicon 上验证 Intel 测试包时，直接启动目标架构的 XCTest runner：

```sh
swift build --build-tests --arch x86_64 --scratch-path .build-native-rosetta
chengwen_rosetta_bin="$(swift build --arch x86_64 --scratch-path .build-native-rosetta --show-bin-path)"
arch -x86_64 "$(xcrun --find xctest)" "$chengwen_rosetta_bin/ChengWenTests.xctest"
```

截图由被测进程绘制。测试中的 OCR 在原生进程内运行；检测到 Rosetta 时，通过 `xcrun swiftc` 为当前主机编译原生辅助进程，读取相同 PNG 并返回候选文字和归一化坐标。调用方核验截图 SHA-256、尺寸与辅助进程架构，再执行原有布局及点击断言。预期文字未识别、识别失败或结果不匹配均会使界面测试失败。辅助进程与截图在每个测试会话结束时清理。

## 公开源码与协作

`Sources/`、`Tests/` 的大小写是接口的一部分；测试目标在 manifest 中明确指定 `Tests/ChengWenTests`。不复制整个工作目录公开：

```sh
python3 scripts/export_source.py /path/to/new/澄闻-source.zip
```

脚本只导出审查后的白名单，包含 MIT LICENSE、隐私/安全/贡献说明、CI、测试、构建脚本和必要资源，附 ZIP 校验和及含执行权限的逐文件清单；先暂存完整三件套再排他发布，目标已存在时拒绝覆盖，失败回滚本次输出。不要导出到 `Sources/` 或 `Tests/`。历史引擎、私有维护记录、缓存与个人材料不进入导出。无 Git 仓库时构建信息的提交/dirty 值为 null，不虚构提交。

GitHub CI 在 macOS 15 的标准 Intel 运行器执行原生测试，并交叉编译两个 Release 目标；它仅执行验证，不部署、不发布。它使用固定官方 Action commit，安装隔离宿主依赖，并通过 `scripts/prepare_ci_tools.py` 校验固定 SHA-256 后，从上游源码构建 FFmpeg/FFprobe 9.1 及 MP3 编码依赖 LAME 4.1。源码分别来自 [FFmpeg 官方发布目录](https://ffmpeg.org/releases/)与 [LAME 官方发布目录](https://sourceforge.net/projects/lame/files/lame/)，归档摘要与官方 Homebrew 配方元数据交叉核对；升级时重新核对版本、来源与摘要。工具、源码及构建日志仅驻留于 `RUNNER_TEMP`，不随应用分发，不上传为附件。FFmpeg 使用 LGPL 默认配置，LAME 为 LGPL-2.0-or-later，应用许可不变。公开日志报告门禁结果；失败时仅补充阶段、源码已声明的失败用例名和项目相对行号，完整验证输出不上传。失败时在受控环境复现对应提交。公开 QA 保留版本、范围、结论与限制，完整日志和逐轮数据保存在受控位置。新增 CI 配置不代表远端已运行通过。变更记录见 [CHANGELOG](../CHANGELOG.md)，贡献及敏感信息反馈分别见 [CONTRIBUTING](../CONTRIBUTING.md)、[SECURITY](../SECURITY.md)。
