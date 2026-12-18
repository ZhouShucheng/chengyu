# ffmpeg（Android）

App 里所有与 ffmpeg 相关的东西都收在这个目录：**版本、裁剪配置、构建脚本、产物**。Dart / Kotlin 侧只调用，不关心二进制从哪来。

## 为什么是自己编，不是用现成包

- FFmpegKit 已在 2025 年停止维护并下架发行版
- 公开包参数不可控，且难保证与本项目的 NDK / 许可一致
- 需要自己能决定保留哪些组件：合流、抽轨、拼接，以及后续多媒体功能可能用到的编解码与滤镜

## 裁剪范围

见 `configure.args`。核心是：

| 能力                    | 是否保留 | 说明                                                                |
| ----------------------- | -------- | ------------------------------------------------------------------- |
| 合流（视频轨 + 音频轨） | ✅       | `-c copy`                                                           |
| 抽音频（无损）          | ✅       | `-vn -c:a copy` → m4a                                               |
| 分段拼接                | ✅       | `concat` 解复用器                                                   |
| 分段裁剪                | ✅       | `-ss` + `-t` + `-c copy`，无损复制                                  |
| 编码 / 转码             | ✅       | 默认组件保留，后续多媒体功能可直接用                                |
| 滤镜 / 缩放             | ✅       | 默认组件保留                                                        |
| 网络协议                | ⚠️       | 仅本机回环 HTTP，供 Dart Range 代理读取片段；无 TLS、不直连外部地址 |
| ffprobe                 | ❌       | 分辨率 / 时长改用 `MediaMetadataRetriever`                          |
| 封面抽帧                | ✅       | 后续可用 `-frames:v 1`；当前优先平台封面                            |

实测（FFmpeg 7.1.1 + NDK 26.1）：arm64-v8a `libffmpeg.so` **14 MB**（未压缩）；release APK **arm64 17.0 MB / armv7 15.6 MB**。原生库用 `useLegacyPackaging` 压缩进 APK，安装时解压到 `nativeLibraryDir`。

## 目录

```text
third_party/ffmpeg/
  version.txt       # 版本 + 下载地址（唯一事实来源）
  configure.args    # configure 开关，一行一个
  build.sh          # 交叉编译，产出 jniLibs/<abi>/libffmpeg.so
  jniLibs/          # 产物，不进 git
    arm64-v8a/libffmpeg.so
    armeabi-v7a/libffmpeg.so
```

Gradle 通过 `jniLibs.srcDirs("../../third_party/ffmpeg/jniLibs")` 直接引用，**不需要复制**。

## 构建

本机（arm64）不跑：NDK 的 clang 是 x86_64，只能靠 qemu，慢到不可用。统一在 CI：

```yaml
# .github/workflows/flutter.yml 的 ffmpeg job
ANDROID_NDK_HOME=$ANDROID_HOME/ndk/26.1.10909125 \
apps/flutter/third_party/ffmpeg/build.sh arm64-v8a armeabi-v7a
```

按 `version.txt` + `configure.args` + `build.sh` 的哈希缓存 `jniLibs/`，改配置才会重编。

## 运行时

- 产物命名为 `libffmpeg.so`，放在 `jniLibs/<abi>/`
- Android 不能从应用数据目录执行二进制；从 `applicationInfo.nativeLibraryDir` 直接 exec（API 29+ 允许）
- 命令由原生层拼装并执行，**不接收任意用户输入作为参数**
- 只处理 `filesDir` / 下载目录下的临时文件；网络输入只放行 Dart 本地回环 Range 代理地址（`http://127.0.0.1:<port>/clip/<token>/input.<ext>`），不允许直连外部域名
- `MediaMerger.trim` 对回环 HTTP 输入传 `-recv_buffer_size 65536`，避免 ffmpeg 将片段前的短 seek 当作顺序读取；该选项只对 HTTP 协议输入生效，本地文件裁剪不传

## 许可

FFmpeg 以 **LGPL-2.1-or-later** 发布（未启用 `--enable-gpl`，不含 GPL 组件）。发布 APK 时需要：

- 在关于页放 LGPL 声明与 FFmpeg 源码地址
- 提供对应版本的源码获取方式（本仓库的 `version.txt` + 构建脚本即可复现）

## 以后加能力

需要 MKV 之外的容器、Opus 音频或字幕时：

1. 在 `configure.args` 增加对应的 `--enable-demuxer=` / `--enable-muxer=` / `--enable-parser=`
2. 更新本文件的裁剪表
3. 推送后 CI 会因配置哈希变化重新编译；看 `apk` job 的体积报告

默认组件已包含常用编解码与滤镜；不要为了单个格式再叠加外部库或额外裁剪，优先用默认能力。
