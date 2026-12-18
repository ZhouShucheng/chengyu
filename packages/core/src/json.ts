export interface JsonPosition {
  line?: number
  column?: number
  position?: number
}

export interface JsonFailure extends JsonPosition {
  ok: false
  message: string
}

export interface JsonParseSuccess {
  ok: true
  value: unknown
}

export type JsonParseResult = JsonParseSuccess | JsonFailure

export interface JsonTextSuccess {
  ok: true
  text: string
  value: unknown
}

export type JsonTextResult = JsonTextSuccess | JsonFailure

const EMPTY_MESSAGE = '内容为空，请先粘贴或导入 JSON'

const JSON_WHITESPACE = new Set([' ', '\t', '\n', '\r'])
const VALID_ESCAPES = new Set(['"', '\\', '/', 'b', 'f', 'n', 'r', 't'])
const HEX_DIGIT = /^[0-9a-fA-F]$/

class JsonSyntaxError {
  readonly failure: JsonFailure

  constructor(failure: JsonFailure) {
    this.failure = failure
  }
}

export function parseJson(text: string): JsonParseResult {
  if (!text.trim()) return { ok: false, message: EMPTY_MESSAGE }

  const syntaxError = findSyntaxError(text)
  if (syntaxError) return syntaxError

  try {
    return { ok: true, value: JSON.parse(text) }
  } catch (error) {
    return toFailure(error, text)
  }
}

export function formatJson(text: string, indent: number, sortKeys: boolean): JsonTextResult {
  const parsed = parseJson(text)
  if (!parsed.ok) return parsed

  const value = sortKeys ? sortDeep(parsed.value) : parsed.value
  const result = JSON.stringify(value, null, indent)
  if (result === undefined) return { ok: false, message: '无法序列化该 JSON' }

  return { ok: true, text: result, value }
}

export function minifyJson(text: string): JsonTextResult {
  const parsed = parseJson(text)
  if (!parsed.ok) return parsed

  const result = JSON.stringify(parsed.value)
  if (result === undefined) return { ok: false, message: '无法序列化该 JSON' }

  return { ok: true, text: result, value: parsed.value }
}

export function describeJson(value: unknown): string {
  if (value === null) return 'null'
  if (Array.isArray(value)) return `数组 · ${value.length} 项`

  switch (typeof value) {
    case 'object':
      return `对象 · ${Object.keys(value as Record<string, unknown>).length} 个键`
    case 'string':
      return '字符串'
    case 'number':
      return '数字'
    case 'boolean':
      return '布尔值'
    default:
      return typeof value
  }
}

export function byteLength(text: string): number {
  return new TextEncoder().encode(text).length
}

export function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`
}

function sortDeep(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(sortDeep)

  if (value && typeof value === 'object') {
    const source = value as Record<string, unknown>
    const sorted: Record<string, unknown> = {}
    for (const key of Object.keys(source).sort()) {
      sorted[key] = sortDeep(source[key])
    }
    return sorted
  }

  return value
}

/**
 * 轻量 JSON 语法校验。
 *
 * 不依赖 JSON.parse 的错误信息（不同 JS 引擎、不同版本的报错格式不一致，
 * 有些甚至不带位置），自己扫描一遍并给出精确的行列号。
 */
function findSyntaxError(text: string): JsonFailure | null {
  let index = 0
  let depth = 0
  const length = text.length
  const MAX_DEPTH = 512

  function locate(position: number): { line: number; column: number } {
    const before = text.slice(0, Math.max(0, Math.min(position, text.length)))
    const lines = before.split('\n')
    return { line: lines.length, column: (lines[lines.length - 1]?.length ?? 0) + 1 }
  }

  function fail(message: string, position = index): never {
    const { line, column } = locate(position)
    throw new JsonSyntaxError({
      ok: false,
      message,
      line,
      column,
      position: Math.max(0, Math.min(position, text.length))
    })
  }

  function skipWhitespace(): void {
    while (index < length && JSON_WHITESPACE.has(text[index])) index += 1
  }

  function isDigit(char: string | undefined): boolean {
    return char !== undefined && char >= '0' && char <= '9'
  }

  function parseString(): void {
    index += 1 // 跳过起始引号

    while (index < length) {
      const char = text[index]

      if (char === '"') {
        index += 1
        return
      }

      if (char === '\\') {
        index += 1
        if (index >= length) fail('字符串在转义符后意外结束')

        const escaped = text[index]

        if (escaped === 'u') {
          for (let offset = 1; offset <= 4; offset += 1) {
            const hex = text[index + offset]
            if (hex === undefined || !HEX_DIGIT.test(hex)) {
              fail('\\u 转义需要 4 位十六进制数字', index + offset)
            }
          }
          index += 4
        } else if (!VALID_ESCAPES.has(escaped)) {
          fail('存在非法的转义字符', index)
        }

        index += 1
        continue
      }

      if (char.charCodeAt(0) < 0x20) {
        fail('字符串中包含非法控制字符')
      }

      index += 1
    }

    fail('字符串缺少结束引号')
  }

  function parseNumber(): void {
    const start = index

    if (text[index] === '-') index += 1

    if (text[index] === '0') {
      index += 1
      if (isDigit(text[index])) fail('数字不能以 0 开头', start)
    } else if (isDigit(text[index])) {
      while (isDigit(text[index])) index += 1
    } else {
      fail('数字格式不正确', start)
    }

    if (text[index] === '.') {
      index += 1
      if (!isDigit(text[index])) fail('小数点后缺少数字', index)
      while (isDigit(text[index])) index += 1
    }

    if (text[index] === 'e' || text[index] === 'E') {
      index += 1
      if (text[index] === '+' || text[index] === '-') index += 1
      if (!isDigit(text[index])) fail('指数部分缺少数字', index)
      while (isDigit(text[index])) index += 1
    }
  }

  function parseObject(): void {
    index += 1 // 跳过 {
    skipWhitespace()

    if (text[index] === '}') {
      index += 1
      return
    }

    while (true) {
      skipWhitespace()

      if (text[index] !== '"') fail('属性名必须用双引号包裹')
      parseString()

      skipWhitespace()
      if (text[index] !== ':') fail('属性名后缺少冒号')
      index += 1

      parseValue()
      skipWhitespace()

      if (text[index] === ',') {
        index += 1
        continue
      }

      if (text[index] === '}') {
        index += 1
        return
      }

      fail('缺少逗号或右花括号')
    }
  }

  function parseArray(): void {
    index += 1 // 跳过 [
    skipWhitespace()

    if (text[index] === ']') {
      index += 1
      return
    }

    while (true) {
      parseValue()
      skipWhitespace()

      if (text[index] === ',') {
        index += 1
        continue
      }

      if (text[index] === ']') {
        index += 1
        return
      }

      fail('缺少逗号或右方括号')
    }
  }

  function parseValue(): void {
    skipWhitespace()

    if (index >= length) fail('JSON 意外结束，可能缺少值或右括号')

    const char = text[index]

    if (char === '{') {
      depth += 1
      if (depth > MAX_DEPTH) fail('JSON 嵌套层级过深（超过 512 层）')
      parseObject()
      depth -= 1
      return
    }
    if (char === '[') {
      depth += 1
      if (depth > MAX_DEPTH) fail('JSON 嵌套层级过深（超过 512 层）')
      parseArray()
      depth -= 1
      return
    }
    if (char === '"') {
      parseString()
      return
    }
    if (char === '-' || isDigit(char)) {
      parseNumber()
      return
    }

    const literals = ['true', 'false', 'null']
    for (const literal of literals) {
      if (text.startsWith(literal, index)) {
        index += literal.length
        return
      }
    }

    fail(`存在意外的字符 "${char}"`)
  }

  try {
    parseValue()
    skipWhitespace()
    if (index < length) fail('JSON 结束后还有多余内容')
    return null
  } catch (error) {
    if (error instanceof JsonSyntaxError) return error.failure
    throw error
  }
}

const MESSAGES: Array<[RegExp, string]> = [
  [/unexpected end of json input/i, 'JSON 意外结束，可能缺少右括号、引号或值'],
  [/unexpected token/i, '存在意外的字符'],
  [/expected property name/i, '此处应为属性名（属性名需要用双引号包裹）'],
  [/expected ':' after property name/i, '属性名后缺少冒号'],
  [/expected ',' or '}'/i, '缺少逗号或右花括号'],
  [/expected ',' or ']'/i, '缺少逗号或右方括号'],
  [/unterminated string/i, '字符串缺少结束引号'],
  [/bad control character/i, '字符串中包含非法控制字符'],
  [/bad escape character/i, '存在非法的转义字符']
]

function toFailure(error: unknown, source: string): JsonFailure {
  const raw = error instanceof Error ? error.message : String(error)
  const message = MESSAGES.find(([pattern]) => pattern.test(raw))?.[1] ?? raw

  const positionMatch = raw.match(/position\s+(\d+)/i)
  const lineColumnMatch = raw.match(/line\s+(\d+)\s+column\s+(\d+)/i)

  let position: number | undefined
  let line: number | undefined
  let column: number | undefined

  if (lineColumnMatch) {
    line = Number(lineColumnMatch[1])
    column = Number(lineColumnMatch[2])
  }

  if (positionMatch) {
    position = Number(positionMatch[1])
    if (line === undefined || column === undefined) {
      const before = source.slice(0, position)
      const lines = before.split('\n')
      line = lines.length
      column = (lines[lines.length - 1]?.length ?? 0) + 1
    }
  }

  return { ok: false, message, line, column, position }
}
