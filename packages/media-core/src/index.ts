/**
 * 媒体解析共享核心。
 *
 * 这里只放平台无关、Web / App 都能用的代码：
 * - MediaPlan 类型与解析客户端的公共接口
 * - 错误码到中文文案的映射
 * - 文件大小、时长、日期的格式化
 * - 本地历史记录的数据结构
 *
 * 不要放 Flutter 组件、平台特定的下载实现或解析适配器。
 */

export * from './media.ts'
export * from './job-stream.ts'
export { HttpResolver, ResolverError } from './client.ts'
export type { FetchLike, HttpResolverOptions, ResolverClient, ResolverErrorInfo } from './client.ts'
export { HttpResolverApi } from './api.ts'
export type {
  AuthSession,
  AuthUser,
  DirectRequest,
  HealthInfo,
  ProfileInput,
  ResolveRequest,
  ResolverApi,
  ResolverApiOptions,
  SyncEnvelope,
  SyncWriteResult
} from './api.ts'
export type {
  CredentialInfo,
  FileNameTemplateInput,
  MediaAssetRole,
  MediaPlan,
  MediaPlanAsset,
  MediaPlanFormat,
  MediaPlanKind,
  MediaPlanLive,
  MediaUnavailableReason,
  PlanRequest,
  ThirdPartyConfig,
  ThirdPartyInfo
} from './types.ts'

export const MEDIA_CORE_VERSION = '0.1.0'
