import assert from 'node:assert/strict'
import { test } from 'node:test'

import { SerialQueue } from '../src/serial-queue.ts'

const delay = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

test('串行队列：同一时刻只跑一个任务，按到达顺序完成', async () => {
  const queue = new SerialQueue(4)
  let running = 0
  let maxRunning = 0
  const order: number[] = []
  const tasks = [0, 1, 2].map((index) =>
    queue.run(async () => {
      running += 1
      maxRunning = Math.max(maxRunning, running)
      await delay(20)
      order.push(index)
      running -= 1
      return index
    })
  )
  const results = await Promise.all(tasks)
  assert.deepEqual(results, [0, 1, 2])
  assert.deepEqual(order, [0, 1, 2])
  assert.equal(maxRunning, 1)
})

test('串行队列：排队超过上限直接拒绝，不吞掉后续任务', async () => {
  const queue = new SerialQueue(2)
  let release: () => void = () => {}
  const first = queue.run(
    () =>
      new Promise<void>((resolve) => {
        release = resolve
      })
  )
  const second = queue.run(async () => undefined)
  assert.equal(queue.size, 2)
  await assert.rejects(() => queue.run(async () => undefined), /queue_full/)
  release()
  await Promise.all([first, second])
  assert.equal(queue.size, 0)
  assert.equal(await queue.run(async () => 'ok'), 'ok')
})

test('串行队列：任务抛错不阻塞后面的任务', async () => {
  const queue = new SerialQueue(2)
  await assert.rejects(
    () =>
      queue.run(async () => {
        throw new Error('boom')
      }),
    /boom/
  )
  assert.equal(await queue.run(async () => 1), 1)
  assert.equal(queue.size, 0)
})
