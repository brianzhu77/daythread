// The `/` menu's items as pure functions (docs/plan/native-phase-1f2.md, Task 1): the editor draws these and the native
// app's list is held to them through fixtures/core/lists/slash.json. Icons and what a pick does stay in the editor.
import { filterSuggestionItems } from '@blocknote/core'
import { en } from '@blocknote/core/locales'

export type SlashKey =
  | 'task' | 'page' | 'link' | 'database' | 'button' | 'synced' | 'smart' | 'csv'
  | 'heading' | 'heading_2' | 'heading_3' | 'quote' | 'numbered_list' | 'bullet_list' | 'paragraph' | 'divider'
  | 'image' | 'file'
export type SlashItem = { key: SlashKey; title: string; aliases: readonly string[]; group: string }

/** BlockNote's slash words with the app's own (B4): a plain line is "Body", the divider "Separator". */
export const slashMenuWords: typeof en.slash_menu = {
  ...en.slash_menu,
  paragraph: { ...en.slash_menu.paragraph, title: 'Body', aliases: [...en.slash_menu.paragraph.aliases, 'body', 'text', '正文'] },
  divider: { ...en.slash_menu.divider, title: 'Separator', aliases: [...en.slash_menu.divider.aliases, 'separator', '---', '分隔线'] },
}

/** The BlockNote 0.56 items the `/` menu keeps, in `getDefaultSlashMenuItems`' order. */
export const slashLibraryKeys = ['heading', 'heading_2', 'heading_3', 'quote', 'numbered_list', 'bullet_list', 'paragraph', 'divider', 'image', 'file'] as const
/** The items Brian uses most, first, in this order. */
export const suggestedSlashKeys = ['bullet_list', 'heading_2'] as const

/** The app's own items' words (title, aliases, group). */
export const appSlashWords: Record<'task' | 'page' | 'link' | 'database' | 'button' | 'synced' | 'smart' | 'csv', { title: string; aliases: readonly string[]; group: string }> = {
  task: { title: 'Task', aliases: ['todo', 'task', '任务'], group: 'Suggested' },
  button: { title: 'Button', aliases: ['button', '按钮'], group: 'Suggested' },
  synced: { title: 'Synced block', aliases: ['synced', 'sync', '同步'], group: 'Suggested' },
  smart: { title: 'Smart note', aliases: ['smart', 'ai', 'summary', 'digest', '智能', '总结'], group: 'Suggested' },
  page: { title: 'Page', aliases: ['page', 'subpage', '页面'], group: 'Suggested' },
  csv: { title: 'CSV', aliases: ['csv', 'import', 'tsv', '导入'], group: 'Other' },
  database: { title: 'Database', aliases: ['database', 'table', 'db', 'chart', 'dashboard', '数据库', '表格', '图表', '仪表盘'], group: 'Suggested' },
  link: { title: 'Link to page', aliases: ['link', '[[', '链接', '引用'], group: 'Suggested' },
}

const appItem = (key: keyof typeof appSlashWords): SlashItem => ({ key, ...appSlashWords[key] })
const libraryItem = (key: (typeof slashLibraryKeys)[number], group?: string): SlashItem => {
  const { title, aliases, group: own } = slashMenuWords[key]
  return { key, title, aliases, group: group ?? own }
}

/** The `/` menu's items for `query`: the web's order, filtered by BlockNote's own `filterSuggestionItems`. Every item
 *  stays in the list (the menu scrolls); a template has no `Page`, `Smart note` or `CSV` (a linked view is all it can make). */
export function slashItems(query: string, options: { onTemplate: boolean; smartNotesOn: boolean }): SlashItem[] {
  const { onTemplate, smartNotesOn } = options
  const suggested = suggestedSlashKeys.map(key => libraryItem(key, 'Suggested'))
  const rest = slashLibraryKeys.filter(key => !(suggestedSlashKeys as readonly string[]).includes(key)).map(key => libraryItem(key))
  const items: SlashItem[] = [
    appItem('task'), ...(onTemplate ? [] : [appItem('page')]), appItem('link'), appItem('database'), appItem('button'), appItem('synced'),
    ...(smartNotesOn && !onTemplate ? [appItem('smart')] : []), ...suggested, ...rest, ...(onTemplate ? [] : [appItem('csv')]),
  ]
  return filterSuggestionItems(items, query)
}

/** The menu's item for one of BlockNote's default items: the whole default item (its shortcut `badge`, its `onItemClick`,
 *  whatever else BlockNote puts on it) with the app's icon and no second line. A key BlockNote does not emit throws when the
 *  menu is built, not when the row is clicked. */
export function libraryMenuItem<T extends { key: string }, I>(defaults: readonly T[], key: string, icon: I): Omit<T, 'subtext' | 'icon'> & { subtext: undefined; icon: I } {
  const found = defaults.find(item => item.key === key)
  if (!found) throw new Error(`BlockNote has no slash item "${key}"`)
  return { ...found, subtext: undefined, icon }
}
