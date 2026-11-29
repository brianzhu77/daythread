// The words a page's title shows, as a pure function with no React: node --test and scripts/export-core-fixtures.ts reach it.
import type { Page } from '../domain/types.ts'

/** An empty title stays empty in the data and reads "Untitled" everywhere it's shown (Jazz f69dd341). */
export function displayPageTitle(page: Pick<Page, 'title'>): string {
  return page.title || 'Untitled'
}
