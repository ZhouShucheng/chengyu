import { downloadExtractedAudio } from '../src/audio-download.ts'
import { config } from '../src/config.ts'
import type { MediaSource, PlatformAdapter } from '../src/platform.ts'
import { downloadBaiduImage, downloadBaiduVideo } from './download.ts'
import { baiduParser } from './parser.ts'

export const baiduAdapter: PlatformAdapter = {
  ...baiduParser,
  async download(item, dir, onProgress, signal) {
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(config.downloadTimeoutMs)])
    if (item.kind === 'video') {
      const result = await downloadBaiduVideo(
        item.source,
        dir,
        item.fileNameBase,
        onProgress,
        timeout,
        item.allowedHost
      )
      return { ...result, label: item.label }
    }
    if (item.kind === 'image') {
      const sources = [item.source, ...(item.fallbackSources ?? [])]
      const result = await downloadBaiduImage(
        sources,
        dir,
        item.fileNameBase,
        onProgress,
        timeout,
        item.allowedHost
      )
      return { ...result, label: item.label }
    }
    if (item.kind === 'audio') {
      const result = await downloadExtractedAudio(
        item,
        dir,
        timeout,
        async (videoSource, tempBase, sig) => {
          const videoItem: MediaSource = {
            ...item,
            kind: 'video',
            label: '临时视频源',
            fileNameBase: tempBase,
            source: videoSource,
            extractFromBase: undefined,
            extractVideoSource: undefined,
            fallbackSources: undefined,
            direct: undefined
          }
          await downloadBaiduVideo(videoItem.source, dir, tempBase, () => {}, sig, item.allowedHost)
        }
      )
      return { fileName: result.fileName, size: result.size, label: result.label }
    }
    throw new Error('unsupported baidu media kind')
  }
}
