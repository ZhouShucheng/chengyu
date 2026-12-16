import { downloadExtractedAudio } from '../src/audio-download.ts'
import { config } from '../src/config.ts'
import type { MediaSource, PlatformAdapter } from '../src/platform.ts'
import { downloadWeiboImage, downloadWeiboVideo } from './download.ts'
import { weiboParser } from './parser.ts'

export const weiboAdapter: PlatformAdapter = {
  ...weiboParser,
  async download(item, dir, onProgress, signal) {
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(config.downloadTimeoutMs)])
    if (item.kind === 'video') {
      const result = await downloadWeiboVideo(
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
      const result = await downloadWeiboImage(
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
          await downloadWeiboVideo(videoItem.source, dir, tempBase, () => {}, sig, item.allowedHost)
        }
      )
      return { fileName: result.fileName, size: result.size, label: result.label }
    }
    throw new Error('unsupported weibo media kind')
  }
}
