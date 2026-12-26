/**
 * Records deterministic golden behavior traces from frozen git tag `v4.3.0`
 * into `port/oracle/<unit>/cases.jsonl`.
 *
 * Every case is executed twice against unmodified `v4.3.0` sources extracted
 * into a temporary directory. If Run 1 and Run 2 disagree on any case, the
 * recorder fails loudly instead of writing noisy fixtures.
 *
 * Usage:
 *   bun port/tools/record_v430.ts
 *   bun port/tools/record_v430.ts --unit W1-2
 */

import { execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const SOURCE_REF = 'v4.3.0'
const REPO_ROOT = resolve(import.meta.dir, '..', '..')
const ORACLE_ROOT = join(REPO_ROOT, 'port', 'oracle')

const EXTRACT_FILES = [
  'src/common/data.d.ts',
  'src/common/types.d.ts',
  'src/common/hostsFn.ts',
  'src/common/normalize.ts',
  'src/common/newlines.ts',
  'src/common/tree.ts',
  'src/main/actions/find/findPositionsInContent.ts',
  'src/main/actions/find/splitContent.ts',
  'src/renderer/components/Editor/hosts_highlight.ts',
  'test/common/mock/normalize.001.input.hosts',
] as const

interface RecordedSuccess {
  readonly id: string
  readonly unit: string
  readonly fn: string
  readonly args: readonly unknown[]
  readonly status: 'ok'
  readonly output: unknown
}

interface RecordedError {
  readonly id: string
  readonly unit: string
  readonly fn: string
  readonly args: readonly unknown[]
  readonly status: 'error'
  readonly error: {
    readonly name: string
    readonly message: string
  }
}

type RecordedCase = RecordedSuccess | RecordedError

interface CaseSpec {
  readonly id: string
  readonly fn: string
  readonly args: readonly unknown[]
  readonly invoke: () => unknown
}

interface UnitSummary {
  readonly unit: string
  readonly cases: number
  readonly path: string
}

function gitShow(ref: string, repoPath: string): string {
  return execFileSync('git', ['show', `${ref}:${repoPath}`], {
    cwd: REPO_ROOT,
    encoding: 'utf8',
    maxBuffer: 10 * 1024 * 1024,
  })
}

function extractV430Workspace(): string {
  const dir = mkdtempSync(join(tmpdir(), 'swh-v430-oracle-'))

  for (const relPath of EXTRACT_FILES) {
    const dest = join(dir, relPath)
    mkdirSync(dirname(dest), { recursive: true })
    writeFileSync(dest, gitShow(SOURCE_REF, relPath), 'utf8')
  }

  writeFileSync(
    join(dir, 'tsconfig.json'),
    JSON.stringify(
      {
        compilerOptions: {
          baseUrl: '.',
          paths: {
            '@common/*': ['src/common/*'],
            '@main/*': ['src/main/*'],
            '@renderer/*': ['src/renderer/*'],
          },
        },
      },
      null,
      2,
    ),
    'utf8',
  )

  const lodashDir = join(dir, 'node_modules', 'lodash')
  mkdirSync(lodashDir, { recursive: true })
  writeFileSync(
    join(lodashDir, 'package.json'),
    JSON.stringify({ name: 'lodash', type: 'module', main: 'index.js' }),
    'utf8',
  )
  writeFileSync(
    join(lodashDir, 'index.js'),
    'export default { cloneDeep: (value) => structuredClone(value) };\n',
    'utf8',
  )

  const codejarDir = join(dir, 'node_modules', 'codejar')
  mkdirSync(codejarDir, { recursive: true })
  writeFileSync(
    join(codejarDir, 'package.json'),
    JSON.stringify({ name: 'codejar', types: 'index.d.ts' }),
    'utf8',
  )
  writeFileSync(
    join(codejarDir, 'index.d.ts'),
    'export interface Position { start: number; end: number; dir?: "->" | "<-" }\n',
    'utf8',
  )

  return dir
}

function executeCase(unit: string, spec: CaseSpec): RecordedCase {
  try {
    const output = spec.invoke()
    return {
      id: spec.id,
      unit,
      fn: spec.fn,
      args: spec.args,
      status: 'ok',
      output: output === undefined ? null : output,
    }
  } catch (err: unknown) {
    const name = err instanceof Error ? err.name : 'UnknownError'
    const message = err instanceof Error ? err.message : String(err)
    return {
      id: spec.id,
      unit,
      fn: spec.fn,
      args: spec.args,
      status: 'error',
      error: { name, message },
    }
  }
}

function recordUnitWithNoiseCheck(unit: string, specs: readonly CaseSpec[]): UnitSummary {
  const run1 = specs.map((spec) => JSON.stringify(executeCase(unit, spec)))
  const run2 = specs.map((spec) => JSON.stringify(executeCase(unit, spec)))

  const noisyIds: string[] = []
  for (let i = 0; i < specs.length; i += 1) {
    if (run1[i] !== run2[i]) {
      noisyIds.push(specs[i].id)
    }
  }

  if (noisyIds.length > 0) {
    throw new Error(`Non-deterministic oracle noise in ${unit}: ${noisyIds.join(', ')}`)
  }

  const outDir = join(ORACLE_ROOT, unit)
  mkdirSync(outDir, { recursive: true })
  const outPath = join(outDir, 'cases.jsonl')
  writeFileSync(outPath, `${run1.join('\n')}\n`, 'utf8')

  return { unit, cases: run1.length, path: outPath }
}

function makeHostsTreeFixture(): Record<string, unknown>[] {
  return [
    { id: '1', title: 'Local 1', type: 'local' },
    {
      id: '2',
      title: 'Folder Inherit',
      type: 'folder',
      folder_mode: 0,
      children: [
        { id: '2.1', title: 'F2-1', type: 'local' },
        { id: '2.2', title: 'F2-2', type: 'local' },
        { id: '2.3', title: 'F2-3', type: 'local' },
      ],
    },
    {
      id: '3',
      title: 'Folder Single',
      type: 'folder',
      folder_mode: 1,
      children: [
        { id: '3.1', title: 'F3-1', type: 'local' },
        { id: '3.2', title: 'F3-2', type: 'local' },
        { id: '3.3', title: 'F3-3', type: 'local' },
        {
          id: '3.4',
          title: 'Nested Multi',
          type: 'folder',
          folder_mode: 2,
          children: [
            { id: '3.4.1', title: 'F3-4-1', type: 'local' },
            { id: '3.4.2', title: 'F3-4-2', type: 'local' },
            { id: '3.4.3', title: 'F3-4-3', type: 'local' },
          ],
        },
      ],
    },
    {
      id: '4',
      title: 'Folder Multi',
      type: 'folder',
      folder_mode: 2,
      children: [
        { id: '4.1', title: 'F4-1', type: 'local' },
        { id: '4.2', title: 'F4-2', type: 'local' },
        { id: '4.3', title: 'F4-3', type: 'local' },
        {
          id: '4.4',
          title: 'Nested Single',
          type: 'folder',
          folder_mode: 1,
          children: [
            { id: '4.4.1', title: 'F4-4-1', type: 'local' },
            { id: '4.4.2', title: 'F4-4-2', type: 'local' },
            { id: '4.4.3', title: 'F4-4-3', type: 'local' },
          ],
        },
      ],
    },
    { id: '5', title: 'Group', type: 'group', include: ['1', '2.1'] },
    { id: '6', title: 'Remote', type: 'remote', url: 'https://example.com/hosts' },
  ]
}

async function buildUnitSpecs(workspace: string): Promise<Record<string, readonly CaseSpec[]>> {
  const load = async (relPath: string): Promise<Record<string, unknown>> =>
    (await import(pathToFileURL(join(workspace, relPath)).href)) as Record<string, unknown>

  const normalizeMod = await load('src/common/normalize.ts')
  const newlinesMod = await load('src/common/newlines.ts')
  const hostsFnMod = await load('src/common/hostsFn.ts')
  const treeMod = await load('src/common/tree.ts')
  const findPosMod = await load('src/main/actions/find/findPositionsInContent.ts')
  const splitMod = await load('src/main/actions/find/splitContent.ts')
  const highlightMod = await load('src/renderer/components/Editor/hosts_highlight.ts')

  const parseLine = normalizeMod['parseLine'] as (line: string) => unknown
  const formatLine = normalizeMod['formatLine'] as (obj: Record<string, unknown>) => string
  const normalize = normalizeMod['default'] as (
    content: string,
    opts?: Record<string, unknown>,
  ) => string
  const normalizeLineEndings = newlinesMod['normalizeLineEndings'] as (s: string) => string
  const getLineEndingForPlatform = newlinesMod['getLineEndingForPlatform'] as (p: string) => string
  const restoreLineEndings = newlinesMod['restoreLineEndings'] as (
    s: string,
    le: '\n' | '\r\n',
  ) => string

  const flattenHosts = hostsFnMod['flatten'] as (list: unknown[]) => unknown[]
  const cleanHostsList = hostsFnMod['cleanHostsList'] as (data: Record<string, unknown>) => unknown
  const findItemById = hostsFnMod['findItemById'] as (list: unknown[], id: string) => unknown
  const getParentOfItem = hostsFnMod['getParentOfItem'] as (list: unknown[], id: string) => unknown
  const updateOneItem = hostsFnMod['updateOneItem'] as (
    list: unknown[],
    item: Record<string, unknown>,
  ) => unknown[]
  const deleteItemById = hostsFnMod['deleteItemById'] as (list: unknown[], id: string) => void
  const setOnStateOfItem = hostsFnMod['setOnStateOfItem'] as (
    list: unknown[],
    id: string,
    on: boolean,
    defaultMode?: number,
    multiSwitchAll?: boolean,
  ) => unknown[]

  const treeFlatten = treeMod['flatten'] as (list: unknown[]) => unknown[]
  const treeGetNodeById = treeMod['getNodeById'] as (list: unknown[], id: string) => unknown

  const findPositions = findPosMod['default'] as (content: string, exp: RegExp) => unknown[]
  const splitContent = splitMod['default'] as (content: string, matches: unknown[]) => unknown[]

  const escapeHtml = highlightMod['escapeHtml'] as (t: string) => string
  const isHostsCommentLine = highlightMod['isHostsCommentLine'] as (l: string) => boolean
  const isValidHostsLine = highlightMod['isValidHostsLine'] as (l: string) => boolean
  const highlightHostsLine = highlightMod['highlightHostsLine'] as (l: string) => string
  const highlightHostsText = highlightMod['highlightHostsText'] as (c: string) => string
  const toggleCommentBySelection = highlightMod['toggleCommentBySelection'] as (
    code: string,
    start: number,
    end: number,
    moveNext?: boolean,
  ) => unknown
  const toggleCommentByLine = highlightMod['toggleCommentByLine'] as (
    code: string,
    lineIdx: number,
    start: number,
    end: number,
  ) => unknown

  const mockNormalizeInput = gitShow(SOURCE_REF, 'test/common/mock/normalize.001.input.hosts')

  const w12Specs: CaseSpec[] = [
    ...[
      ['parse_simple', '127.0.0.1 localhost'],
      ['parse_multi_domains_comment', '127.0.0.1   a.test\tb.test   # note #2'],
      ['parse_comment_only', '   # pure comment'],
      ['parse_blank', '   '],
      ['parse_ipv6', '::1\t\tlocalhost ip6-localhost # 🚀 ipv6'],
      ['parse_ip_only', '127.0.0.1'],
    ].map(([id, line]) => ({
      id,
      fn: 'parseLine',
      args: [line],
      invoke: () => parseLine(line),
    })),
    ...[
      ['format_full', { ip: '127.0.0.1', domains: ['a.test', 'b.test'], comment: 'note' }],
      ['format_no_comment', { ip: '127.0.0.1', domains: ['localhost'], comment: '' }],
      ['format_comment_only', { comment: 'invalid hosts (repeated): 127.0.0.1 a.test' }],
      ['format_empty', {}],
    ].map(([id, obj]) => ({
      id: id as string,
      fn: 'formatLine',
      args: [obj],
      invoke: () => formatLine(obj as Record<string, unknown>),
    })),
    {
      id: 'normalize_passthrough_false',
      fn: 'normalize',
      args: [mockNormalizeInput, { remove_duplicate_records: false }],
      invoke: () => normalize(mockNormalizeInput, { remove_duplicate_records: false }),
    },
    {
      id: 'normalize_mock_001_dedup',
      fn: 'normalize',
      args: [mockNormalizeInput, { remove_duplicate_records: true }],
      invoke: () => normalize(mockNormalizeInput, { remove_duplicate_records: true }),
    },
    {
      id: 'normalize_ipv4_ipv6_same_domain',
      fn: 'normalize',
      args: [
        '127.0.0.1 example.com\n::1 example.com\n10.0.0.1 example.com\nfe80::1 example.com',
        { remove_duplicate_records: true },
      ],
      invoke: () =>
        normalize(
          '127.0.0.1 example.com\n::1 example.com\n10.0.0.1 example.com\nfe80::1 example.com',
          { remove_duplicate_records: true },
        ),
    },
    {
      id: 'normalize_empty',
      fn: 'normalize',
      args: ['', { remove_duplicate_records: true }],
      invoke: () => normalize('', { remove_duplicate_records: true }),
    },
    ...[
      ['newlines_mixed', 'a\r\nb\rc\nd'],
      ['newlines_empty', ''],
      ['newlines_only_crlf', '\r\n\r\n'],
    ].map(([id, input]) => ({
      id,
      fn: 'normalizeLineEndings',
      args: [input],
      invoke: () => normalizeLineEndings(input),
    })),
    ...(['win32', 'linux', 'darwin'] as const).map((platform) => ({
      id: `line_ending_${platform}`,
      fn: 'getLineEndingForPlatform',
      args: [platform],
      invoke: () => getLineEndingForPlatform(platform),
    })),
    {
      id: 'restore_crlf',
      fn: 'restoreLineEndings',
      args: ['a\nb\rc\r\n', '\r\n'],
      invoke: () => restoreLineEndings('a\nb\rc\r\n', '\r\n'),
    },
    {
      id: 'restore_lf',
      fn: 'restoreLineEndings',
      args: ['a\r\nb\rc', '\n'],
      invoke: () => restoreLineEndings('a\r\nb\rc', '\n'),
    },
  ]

  const dirtyBasicData = {
    list: [
      { id: 'f1', type: 'folder', content: 'stale' },
      { id: 'g1', type: 'group', content: 'stale' },
      { id: 'l1', type: 'local', content: 'keep' },
    ],
    trashcan: [],
    version: [4, 3, 0, 0],
  }

  const preOnTopList = [
    { id: '1', type: 'local' },
    { id: '2', type: 'local', on: true },
    { id: '3', type: 'local', on: true },
  ]

  const nestedAllSwitchTree = [
    {
      id: 'f1',
      type: 'folder',
      folder_mode: 2,
      on: false,
      children: [
        { id: 'c1', type: 'local', on: false },
        { id: 'c2', type: 'local', on: true },
        {
          id: 'sub',
          type: 'folder',
          folder_mode: 1,
          on: false,
          children: [
            { id: 's1', type: 'local', on: false },
            { id: 's2', type: 'local', on: false },
          ],
        },
      ],
    },
  ]

  const w13Specs: CaseSpec[] = [
    {
      id: 'flatten_hosts_tree',
      fn: 'hostsFn.flatten',
      args: [makeHostsTreeFixture()],
      invoke: () => flattenHosts(makeHostsTreeFixture()),
    },
    {
      id: 'clean_hosts_list',
      fn: 'hostsFn.cleanHostsList',
      args: [structuredClone(dirtyBasicData)],
      invoke: () => cleanHostsList(structuredClone(dirtyBasicData)),
    },
    {
      id: 'find_item_nested',
      fn: 'hostsFn.findItemById',
      args: [makeHostsTreeFixture(), '3.4.2'],
      invoke: () => findItemById(makeHostsTreeFixture(), '3.4.2'),
    },
    {
      id: 'find_item_missing',
      fn: 'hostsFn.findItemById',
      args: [makeHostsTreeFixture(), 'nonexistent'],
      invoke: () => findItemById(makeHostsTreeFixture(), 'nonexistent'),
    },
    {
      id: 'parent_top_level',
      fn: 'hostsFn.getParentOfItem',
      args: [makeHostsTreeFixture(), '1'],
      invoke: () => getParentOfItem(makeHostsTreeFixture(), '1'),
    },
    {
      id: 'parent_nested',
      fn: 'hostsFn.getParentOfItem',
      args: [makeHostsTreeFixture(), '4.4.2'],
      invoke: () => getParentOfItem(makeHostsTreeFixture(), '4.4.2'),
    },
    {
      id: 'update_one_item',
      fn: 'hostsFn.updateOneItem',
      args: [makeHostsTreeFixture(), { id: '2.2', title: 'Renamed', on: true }],
      invoke: () => updateOneItem(makeHostsTreeFixture(), { id: '2.2', title: 'Renamed', on: true }),
    },
    {
      id: 'delete_nested_item',
      fn: 'hostsFn.deleteItemById',
      args: [makeHostsTreeFixture(), '3.4.1'],
      invoke: () => {
        const list = makeHostsTreeFixture()
        deleteItemById(list, '3.4.1')
        return list
      },
    },
    {
      id: 'set_on_top_single_mode',
      fn: 'hostsFn.setOnStateOfItem',
      args: [structuredClone(preOnTopList), '1', true, 1, false],
      invoke: () => setOnStateOfItem(structuredClone(preOnTopList), '1', true, 1, false),
    },
    {
      id: 'set_on_top_multi_mode',
      fn: 'hostsFn.setOnStateOfItem',
      args: [structuredClone(preOnTopList), '1', true, 2, false],
      invoke: () => setOnStateOfItem(structuredClone(preOnTopList), '1', true, 2, false),
    },
    {
      id: 'set_on_folder_inherit_single',
      fn: 'hostsFn.setOnStateOfItem',
      args: [
        setOnStateOfItem(makeHostsTreeFixture(), '2.1', true, 0, false),
        '2.3',
        true,
        1,
        false,
      ],
      invoke: () => {
        const step1 = setOnStateOfItem(makeHostsTreeFixture(), '2.1', true, 0, false)
        return setOnStateOfItem(step1, '2.3', true, 1, false)
      },
    },
    {
      id: 'set_on_folder_single_overrides_default_multi',
      fn: 'hostsFn.setOnStateOfItem',
      args: [
        setOnStateOfItem(makeHostsTreeFixture(), '3.1', true, 2, false),
        '3.2',
        true,
        2,
        false,
      ],
      invoke: () => {
        const step1 = setOnStateOfItem(makeHostsTreeFixture(), '3.1', true, 2, false)
        return setOnStateOfItem(step1, '3.2', true, 2, false)
      },
    },
    {
      id: 'set_on_folder_multi_overrides_default_single',
      fn: 'hostsFn.setOnStateOfItem',
      args: [
        setOnStateOfItem(makeHostsTreeFixture(), '3.4.1', true, 1, false),
        '3.4.2',
        true,
        1,
        false,
      ],
      invoke: () => {
        const step1 = setOnStateOfItem(makeHostsTreeFixture(), '3.4.1', true, 1, false)
        return setOnStateOfItem(step1, '3.4.2', true, 1, false)
      },
    },
    {
      id: 'set_on_switch_all_folder_on',
      fn: 'hostsFn.setOnStateOfItem',
      args: [structuredClone(nestedAllSwitchTree), 'f1', true, 2, true],
      invoke: () => setOnStateOfItem(structuredClone(nestedAllSwitchTree), 'f1', true, 2, true),
    },
    {
      id: 'set_on_switch_all_child_turns_parent_off',
      fn: 'hostsFn.setOnStateOfItem',
      args: [
        setOnStateOfItem(structuredClone(nestedAllSwitchTree), 'f1', true, 2, true),
        'c2',
        false,
        2,
        true,
      ],
      invoke: () => {
        const allOn = setOnStateOfItem(structuredClone(nestedAllSwitchTree), 'f1', true, 2, true)
        return setOnStateOfItem(allOn, 'c2', false, 2, true)
      },
    },
    {
      id: 'set_on_missing_id_noop',
      fn: 'hostsFn.setOnStateOfItem',
      args: [structuredClone(preOnTopList), 'missing', true, 1, false],
      invoke: () => setOnStateOfItem(structuredClone(preOnTopList), 'missing', true, 1, false),
    },
    {
      id: 'tree_flatten_with_nulls',
      fn: 'tree.flatten',
      args: [[{ id: 'a', children: [{ id: 'b' }] }, null, { id: 'c' }]],
      invoke: () => treeFlatten([{ id: 'a', children: [{ id: 'b' }] }, null, { id: 'c' }]),
    },
    {
      id: 'tree_get_node_by_id',
      fn: 'tree.getNodeById',
      args: [makeHostsTreeFixture(), '4.4.3'],
      invoke: () => treeGetNodeById(makeHostsTreeFixture(), '4.4.3'),
    },
  ]

  const findSample1 = 'abc12 abc123 abc'
  const findSample2 = 'abc12 abc123 abc\nxyza3b'
  const findSample3 = 'abc12 abc123 abc44'
  const findSample4 = '127.0.0.1 alpha.local\n127.0.0.1 beta.local\n# alpha comment'

  const w14Specs: CaseSpec[] = [
    ...[
      ['find_basic_1', findSample1, 'bc', 'ig'],
      ['find_basic_2', findSample2, 'a\\w*3', 'ig'],
      ['find_multiline_match', 'line1\nfoo\nbar\nline4\nfoo\nbar', 'foo\\nbar', 'g'],
      ['find_no_match', findSample1, 'zzz', 'g'],
      ['find_hosts_case_sensitive', findSample4, 'alpha', 'g'],
      ['find_hosts_unicode', '127.0.0.1 café.local # café', 'café', 'g'],
    ].map(([id, content, pattern, flags]) => ({
      id,
      fn: 'findPositionsInContent',
      args: [content, { pattern, flags }],
      invoke: () => findPositions(content, new RegExp(pattern, flags)),
    })),
    {
      id: 'split_basic_1',
      fn: 'splitContent',
      args: [findSample3, findPositions(findSample3, /bc/gi)],
      invoke: () => splitContent(findSample3, findPositions(findSample3, /bc/gi)),
    },
    {
      id: 'split_empty_matches',
      fn: 'splitContent',
      args: [findSample3, []],
      invoke: () => splitContent(findSample3, []),
    },
    {
      id: 'escape_html_all',
      fn: 'escapeHtml',
      args: [`<a href="x">&'test'`],
      invoke: () => escapeHtml(`<a href="x">&'test'`),
    },
    ...[
      ['is_comment_true', '  # localhost'],
      ['is_comment_false', '127.0.0.1 localhost # c'],
    ].map(([id, line]) => ({
      id,
      fn: 'isHostsCommentLine',
      args: [line],
      invoke: () => isHostsCommentLine(line),
    })),
    ...[
      ['is_valid_ipv4', '  127.0.0.1 localhost'],
      ['is_valid_ipv6', '::1 localhost'],
      ['is_valid_invalid', 'foo <bar>'],
      ['is_valid_empty', ''],
    ].map(([id, line]) => ({
      id,
      fn: 'isValidHostsLine',
      args: [line],
      invoke: () => isValidHostsLine(line),
    })),
    ...[
      ['hl_line_empty', ''],
      ['hl_line_comment', '  # localhost'],
      ['hl_line_ip', '  127.0.0.1 localhost'],
      ['hl_line_ipv6', '::1 ip6-localhost'],
      ['hl_line_error_escape', 'foo <bar>'],
    ].map(([id, line]) => ({
      id,
      fn: 'highlightHostsLine',
      args: [line],
      invoke: () => highlightHostsLine(line),
    })),
    {
      id: 'hl_text_multiline_crlf',
      fn: 'highlightHostsText',
      args: ['127.0.0.1 localhost\r\n# ok\r\n'],
      invoke: () => highlightHostsText('127.0.0.1 localhost\r\n# ok\r\n'),
    },
    {
      id: 'toggle_sel_single_move_next',
      fn: 'toggleCommentBySelection',
      args: ['127.0.0.1 localhost\nfoo', 0, 0, true],
      invoke: () => toggleCommentBySelection('127.0.0.1 localhost\nfoo', 0, 0, true),
    },
    {
      id: 'toggle_sel_multiline',
      fn: 'toggleCommentBySelection',
      args: ['127.0.0.1 localhost\nfoo', 0, 23, false],
      invoke: () => toggleCommentBySelection('127.0.0.1 localhost\nfoo', 0, 23, false),
    },
    {
      id: 'toggle_sel_blank_noop',
      fn: 'toggleCommentBySelection',
      args: ['foo\n\nbar', 4, 4, true],
      invoke: () => toggleCommentBySelection('foo\n\nbar', 4, 4, true),
    },
    {
      id: 'toggle_sel_uncomment_indented',
      fn: 'toggleCommentBySelection',
      args: ['  # foo\nbar', 4, 7, false],
      invoke: () => toggleCommentBySelection('  # foo\nbar', 4, 7, false),
    },
    {
      id: 'toggle_sel_crlf',
      fn: 'toggleCommentBySelection',
      args: ['foo\r\nbar', 0, 0, true],
      invoke: () => toggleCommentBySelection('foo\r\nbar', 0, 0, true),
    },
    {
      id: 'toggle_line_gutter_valid',
      fn: 'toggleCommentByLine',
      args: ['foo\nbar', 1, 0, 0],
      invoke: () => toggleCommentByLine('foo\nbar', 1, 0, 0),
    },
    {
      id: 'toggle_line_gutter_oob',
      fn: 'toggleCommentByLine',
      args: ['foo\nbar', 9, 0, 0],
      invoke: () => toggleCommentByLine('foo\nbar', 9, 0, 0),
    },
  ]

  return {
    'W1-2': w12Specs,
    'W1-3': w13Specs,
    'W1-4': w14Specs,
  }
}

async function main(): Promise<void> {
  const unitFlagIdx = process.argv.indexOf('--unit')
  const requestedUnit = unitFlagIdx >= 0 ? process.argv[unitFlagIdx + 1] : undefined

  const workspace = extractV430Workspace()
  try {
    const allUnits = await buildUnitSpecs(workspace)
    const targetUnits = requestedUnit ? [requestedUnit] : Object.keys(allUnits)

    const summaries: UnitSummary[] = []
    for (const unit of targetUnits) {
      const specs = allUnits[unit]
      if (!specs) {
        throw new Error(`Unknown unit "${unit}". Available: ${Object.keys(allUnits).join(', ')}`)
      }
      summaries.push(recordUnitWithNoiseCheck(unit, specs))
    }

    for (const summary of summaries) {
      console.log(`Recorded ${summary.unit}: ${summary.cases} deterministic cases -> ${summary.path}`)
    }
  } finally {
    rmSync(workspace, { recursive: true, force: true })
  }
}

await main()
