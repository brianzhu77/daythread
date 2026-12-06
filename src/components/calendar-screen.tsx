import { Link } from '@tanstack/react-router'
import type { LocalDate, Page, Task } from '../domain/types'
import { getCalendarTasks } from '../domain/workspace'
import { DateTag } from './date-tag'
import { ArrowLeftIcon, ArrowRightIcon } from './icons'
import { FutureDayPrompt } from './future-day'
import { addDays } from './dates'
import { calendarPage, cardPreview, cardTitle, DAYS_SHOWN, fullWeekday, historyWords, loadingWords, monthDay as monthDayOf, relativeWord } from './calendar-days'
import { useWorkspace } from './use-day'

/**
 * Calendar tab (craft-v1 §5.4, feature map C2): one header per day, that day's page as a card,
 * then its planned tasks. Browsing never creates a page; opening a day goes through /day/$date.
 * A future day without a page is greyed and asks before creating it (date navigation rules R4).
 */
export function CalendarScreen({ from, today }: { from: LocalDate; today: LocalDate }) {
  const { workspace } = useWorkspace()
  if (!workspace) return <p className="loading">{loadingWords}</p>
  const days = Array.from({ length: DAYS_SHOWN }, (_, i) => addDays(from, i))

  return (
    <div className="list-screen">
      <h1 className="large-title">Calendar</h1>
      {/* Earlier and Later never move; Today sits last, away from the aligned edge, and is hidden (keeping its space) when already there. */}
      <nav className="calendar-nav" aria-label="Move through days">
        <Link to="/calendar" search={{ date: addDays(from, -DAYS_SHOWN) }} className="pill">
          <ArrowLeftIcon />
          Earlier
        </Link>
        <Link to="/calendar" search={{ date: addDays(from, DAYS_SHOWN) }} className="pill">
          Later
          <ArrowRightIcon />
        </Link>
        <Link to="/calendar" search={{}} className={`pill ${from === today ? 'invisible' : ''}`}>
          Today
        </Link>
      </nav>
      {days.map(d => {
        const page = calendarPage(workspace, d)
        // Past days need the placements as they were that day (feature map K3); that query isn't in the domain yet.
        const tasks = d >= today ? getCalendarTasks(workspace, d) : null
        return <CalendarDay key={d} date={d} today={today} page={page} tasks={tasks} />
      })}
    </div>
  )
}

function CalendarDay({ date, today, page, tasks }: { date: LocalDate; today: LocalDate; page: Page | null; tasks: Task[] | null }) {
  const relative = relativeWord(date, today)
  const monthDay = monthDayOf(date)
  const weekdayName = fullWeekday(date)
  const unopened = date > today && !page
  const title = (
    <>
      {monthDay}
      {relative && <span className={`relative ${date === today ? 'is-today' : ''}`}> · {relative}</span>}
      <span className="weekday"> · {weekdayName}</span>
    </>
  )
  return (
    <section className={`calendar-day ${unopened ? 'is-future' : ''}`} aria-label={`${monthDay}, ${weekdayName}`}>
      <h2 className="day-header">
        {unopened ? (
          <FutureDayPrompt date={date}>{title}</FutureDayPrompt>
        ) : (
          <Link to="/day/$date" params={{ date }}>
            {title}
          </Link>
        )}
      </h2>
      {/* A page with nothing written gets no card: the date links to it and its tasks are listed below. */}
      {page && cardPreview(page) && (
        <Link to="/day/$date" params={{ date }} className="note-card">
          <strong>{cardTitle(date, today)}</strong>
          <span className="note-preview">{cardPreview(page)}</span>
        </Link>
      )}
      {tasks === null ? (
        <p className="quiet day-empty">{historyWords(Boolean(page))}</p>
      ) : tasks.length ? (
        <ul className="plain task-list">
          {tasks.map(t => (
            <li key={t.id} className="calendar-task">
              <span className="check-mark" aria-hidden="true" />
              <span className="task-title">{t.title}</span>
              <DateTag task={t} today={today} />
            </li>
          ))}
        </ul>
      ) : null}
    </section>
  )
}
