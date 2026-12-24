/**
 * 单通道串行队列：同一时刻只执行一个任务，其余按到达顺序排队。
 *
 * 用于限制「内存开销很大」的外部进程：签名求解一次峰值约 300 MB，
 * 512 MB 的实例同时跑两个就会被 OOM 杀掉，所以必须串起来跑。
 */
export class SerialQueue {
  private tail: Promise<void> = Promise.resolve()
  private pending = 0
  private readonly maxPending: number

  constructor(maxPending = 4) {
    this.maxPending = maxPending
  }

  /** 当前等待（含正在执行）的任务数。 */
  get size(): number {
    return this.pending
  }

  /**
   * 排队执行任务；排队的任务超过上限时直接抛出 `queue_full`，由调用方
   * 转成可重试错误，避免请求在队列里等到客户端超时。
   */
  run<T>(task: () => Promise<T>): Promise<T> {
    if (this.pending >= this.maxPending) {
      return Promise.reject(new Error('queue_full'))
    }
    this.pending += 1
    const previous = this.tail
    let release: () => void = () => {}
    this.tail = new Promise<void>((resolve) => {
      release = resolve
    })
    return previous.then(task).finally(() => {
      this.pending -= 1
      release()
    })
  }
}
