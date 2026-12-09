// Moving lines in a page's tree (line-drag.ts on a phone): what's held lands before or after its target, as its siblings.
import { inlineText, type EditorNode } from './editor-document.ts'

export type DropPlace = 'before' | 'after'

/**
 * The document with `moving` (in document order, each with its own children) taken out and put before or after `to`,
 * as its siblings. Null when nothing would move: a target inside what's held, or one that isn't there.
 */
export function moveInTree(doc: readonly EditorNode[], moving: readonly string[], to: { id: string; place: DropPlace }): EditorNode[] | null {
  const ids = new Set(moving)
  if (!ids.size || ids.has(to.id)) return null
  const held: EditorNode[] = []
  const strip = (list: readonly EditorNode[]): EditorNode[] => list.flatMap(n => {
    if (ids.has(n.id)) { held.push(n); return [] }
    return [n.children?.length ? { ...n, children: strip(n.children) } : n]
  })
  const rest = strip(doc)
  if (!held.length) return null
  let placed = false
  const put = (list: readonly EditorNode[]): EditorNode[] => list.flatMap(n => {
    const kept = n.children?.length ? { ...n, children: put(n.children) } : n
    if (n.id !== to.id) return [kept]
    placed = true
    return to.place === 'before' ? [...held, kept] : [kept, ...held]
  })
  const out = put(rest)
  return placed ? out : null
}

/**
 * What a press holds, in words (the drag chip): the first held block's words trimmed, or Image / Synced block / Empty line;
 * cut to 40 code points (39 and `…`, trimmed at the end); then ` · N line(s)` for the others held.
 */
export function heldLabel(held: readonly EditorNode[]): string {
  const first = held[0]!, words = inlineText(first.content).trim() || (first.type === 'image' ? 'Image' : first.type === 'syncedBlock' ? 'Synced block' : 'Empty line')
  return `${[...words].length > 40 ? `${[...words].slice(0, 39).join('').trimEnd()}…` : words}${held.length > 1 ? ` · ${held.length - 1} ${held.length === 2 ? 'line' : 'lines'}` : ''}`
}

/** The notice of a drop: `Moved '<inlineText(first.content)>'`, or `Moved 'block'` when that is empty. */
export function movedNotice(first: EditorNode): string {
  return `Moved '${inlineText(first.content) || 'block'}'`
}
