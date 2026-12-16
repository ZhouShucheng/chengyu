export function extensionOf(fileName: string): string {
  const dot = fileName.lastIndexOf('.')
  return dot > 0 ? fileName.slice(dot) : ''
}

export function baseWithoutExtension(fileName: string): string {
  const dot = fileName.lastIndexOf('.')
  return dot > 0 ? fileName.slice(0, dot) : fileName
}

export function resolutionOf(label: string): string {
  return /^\d+×\d+$/.test(label) ? label : ''
}

export function platformLabel(platform: string): string {
  if (platform === 'kuaishou') return '快手'
  if (platform === 'bilibili') return 'B站'
  if (platform === 'baidu') return '百度'
  if (platform === 'weibo') return '微博'
  return '抖音'
}

export function kindLabel(kind: 'video' | 'images' | 'live'): string {
  if (kind === 'images') return '图文'
  if (kind === 'live') return '实况'
  return '视频'
}
