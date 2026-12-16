import { downloadExtractedAudio } from '../src/audio-download.ts'
import { config } from '../src/config.ts'
import type { PlatformAdapter } from '../src/platform.ts'
import { downloadDouyinImage, downloadDouyinVideo } from './download.ts'
import { douyinParser } from './parser.ts'

export const douyinAdapter: PlatformAdapter = {
  ...douyinParser,
  download(item, dir, onProgress, signal) {
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(config.downloadTimeoutMs)])
    if (item.kind === 'video') {
      return downloadDouyinVideo(
        item.source,
        dir,
        item.fileNameBase,
        onProgress,
        timeout,
        item.allowedHost,
        item.maxHeight
      )
    }
    if (item.kind === 'audio') {
      return downloadExtractedAudio(item, dir, timeout, async (videoSource, tempBase, sig) => {
        await downloadDouyinVideo(
          videoSource,
          dir,
          tempBase,
          onProgress,
          sig,
          item.allowedHost,
          item.maxHeight
        )
      })
    }
    return downloadDouyinImage(
      item.source,
      dir,
      item.fileNameBase,
      onProgress,
      timeout,
      item.allowedHost
    )
  }
}
