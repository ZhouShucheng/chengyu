import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { fileURLToPath } from 'node:url'
import ts from 'typescript'

const schema = JSON.parse(
  readFileSync(new URL('../../contract/schema/media-plan.schema.json', import.meta.url), 'utf8')
)

const typesPath = fileURLToPath(new URL('../src/types.ts', import.meta.url))
const program = ts.createProgram([typesPath], {
  target: ts.ScriptTarget.ES2022,
  module: ts.ModuleKind.ESNext,
  moduleResolution: ts.ModuleResolutionKind.Bundler,
  allowImportingTsExtensions: true,
  noEmit: true,
  skipLibCheck: true
})
const checker = program.getTypeChecker()
const source = program.getSourceFile(typesPath)
assert.ok(source, '找不到 types.ts')

function getInterface(name: string): ts.InterfaceDeclaration {
  for (const statement of source.statements) {
    if (ts.isInterfaceDeclaration(statement) && statement.name.text === name) {
      return statement
    }
  }
  throw new Error(`types.ts 缺少接口 ${name}`)
}

function propsOf(declaration: ts.InterfaceDeclaration): Map<string, ts.PropertySignature> {
  const props = new Map<string, ts.PropertySignature>()
  for (const member of declaration.members) {
    if (ts.isPropertySignature(member) && member.name && ts.isIdentifier(member.name)) {
      props.set(member.name.text, member)
    }
  }
  return props
}

function assertShape(
  interfaceName: string,
  schemaNode: {
    properties: Record<string, unknown>
    required?: string[]
  }
): void {
  const props = propsOf(getInterface(interfaceName))
  const required = new Set(schemaNode.required ?? [])
  assert.deepEqual(
    [...props.keys()].sort(),
    Object.keys(schemaNode.properties).sort(),
    `${interfaceName} 字段集合与 schema 不一致`
  )
  for (const [key, prop] of props) {
    assert.equal(
      Boolean(prop.questionToken),
      !required.has(key),
      `${interfaceName}.${key} 可选项与 schema required 不一致`
    )
  }
}

function unionStrings(typeNode: ts.TypeNode): string[] {
  let node: ts.TypeNode = typeNode
  if (ts.isTypeReferenceNode(node)) {
    const symbol = checker.getSymbolAtLocation(node.typeName)
    const alias = symbol?.declarations?.find(ts.isTypeAliasDeclaration)
    assert.ok(alias, `无法解析类型别名 ${node.getText(source)}`)
    node = alias.type
  }
  if (ts.isParenthesizedTypeNode(node)) node = node.type
  assert.ok(ts.isUnionTypeNode(node), `不是字符串字面量联合类型：${node.getText(source)}`)
  return node.types
    .map((item) => {
      assert.ok(
        ts.isLiteralTypeNode(item) && ts.isStringLiteral(item.literal),
        '联合类型包含非字符串字面量'
      )
      return item.literal.text
    })
    .sort()
}

function assertEnum(interfaceName: string, propName: string, expected: string[]): void {
  const prop = propsOf(getInterface(interfaceName)).get(propName)
  assert.ok(prop?.type, `${interfaceName}.${propName} 缺少类型`)
  assert.deepEqual(
    unionStrings(prop.type),
    [...expected].sort(),
    `${interfaceName}.${propName} 枚举与 schema 不一致`
  )
}

test('TypeScript MediaPlan 类型字段集合、必填项与 schema 一致', () => {
  assertShape('MediaPlan', schema)
  assertShape('MediaPlanAsset', schema.definitions.asset)
  assertShape('MediaPlanLive', schema.properties.live)
})

test('TypeScript MediaPlan 枚举与 schema 一致', () => {
  assertEnum('MediaPlan', 'kind', schema.properties.kind.enum)
  assertEnum('MediaPlan', 'format', schema.properties.format.enum)
  assertEnum('MediaPlanLive', 'provider', schema.properties.live.properties.provider.enum)
  assertEnum('MediaPlanLive', 'reason', schema.properties.live.properties.reason.enum)
  assertEnum('MediaPlanAsset', 'role', schema.definitions.asset.properties.role.enum)
  assertEnum(
    'MediaPlanAsset',
    'unavailableReason',
    schema.definitions.asset.properties.unavailableReason.enum
  )
})
