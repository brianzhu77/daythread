// The words a repeat's fields are named with, shared by a template's Repeat menu (database-menu.tsx) and a to-do's
// (todo-repeat.tsx). Never imports React or a .tsx file: node --test and scripts/export-core-fixtures.ts reach it.

export const weekdayNames: readonly string[] = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
export const inWeekOrder = (days: readonly number[], weekStart: number) => [...days].sort((a, b) => (a - weekStart + 7) % 7 - (b - weekStart + 7) % 7)
export const everyNames = { day: 'Daily', week: 'Weekly', month: 'Monthly', year: 'Yearly' } as const
