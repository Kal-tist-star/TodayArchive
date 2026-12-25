export interface Diary {
  id: string
  title: string
  body: string
  mood: string
  weather: string
  tags: string
  date: string
  time: string
  favorite: boolean
  photoId: string
}

export interface Draft {
  title: string
  body: string
  mood: string
  weather: string
  tags: string
  date: string
  time: string
  favorite: boolean
  photoId: string
}

export interface PrivateEntry {
  id: string
  sealed: string
}

export interface DailyTask {
  id: string
  label: string
  repeat: boolean
  addedOn: string
  doneOn: string
  rewardedOn: string
}

export interface BinItem {
  id: string
  expires: number
  locked: boolean
  data: string
}

export interface Letter {
  id: string
  due: string
  text: string
}

export interface DailyProgress {
  day: string
  total: number
  done: number
}

export interface Notebook {
  history: DailyProgress[]
  bin: BinItem[]
  letters: Letter[]
  schema: number
  diaries: Diary[]
  privateEntries: PrivateEntry[]
  created: number
  nickname: string
  keeper: string
  tasks: DailyTask[]
  taskXp: number
  rewardDay: string
  earnedToday: number
  rewardedLabels: string[]
  bonusDay: string
}

export const MOODS: string[] = ['开心', '平静', '激动', '难过', '生气', '疲惫', '焦虑', '无语']
export const WEATHER: string[] = ['晴天', '多云', '阴天', '小雨', '大雨', '雷雨', '下雪', '大风']
export interface RewardHistory {
  visits: string[]
  badges: number[]
}

export function grantRewards(old: RewardHistory, today: string, met: boolean[]): RewardHistory {
  const visits: string[] = old.visits.includes(today) ? old.visits : old.visits.concat([today])
  const badges: number[] = old.badges.slice()
  met.forEach((earned: boolean, index: number): void => {
    if (earned && !badges.includes(index)) {
      badges.push(index)
    }
  })
  return { visits: visits, badges: badges }
}

export function rewardXp(history: RewardHistory): number {
  return history.badges.reduce((sum: number, index: number): number =>
    sum + (index === 6 || index === 7 ? 50 : 30), history.visits.length * 5)
}

export const MAX_DIARIES: number = 500
export const MAX_TASK_LABEL_LENGTH: number = 36

function pad(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString()
}

export function localDate(now: Date): string {
  return now.getFullYear().toString() + '-' + pad(now.getMonth() + 1) + '-' + pad(now.getDate())
}

export function localTime(now: Date): string {
  return pad(now.getHours()) + ':' + pad(now.getMinutes())
}

export function period(now: Date): number {
  const hour: number = now.getHours()
  if (hour < 6 || hour >= 22) {
    return 3
  }
  if (hour < 12) {
    return 0
  }
  return hour < 18 ? 1 : 2
}

export function emptyNotebook(): Notebook {
  const blank: Notebook = {
    schema: 1, history: [], bin: [], letters: [], diaries: [], privateEntries: [], created: 0,
    nickname: '', keeper: '星璃', tasks: [], taskXp: 0, rewardDay: '', earnedToday: 0, rewardedLabels: [], bonusDay: ''
  }
  return blank
}

export function newDraft(now: Date): Draft {
  const draft: Draft = {
    title: '', body: '', mood: '平静', weather: '晴天', tags: '',
    date: localDate(now), time: localTime(now), favorite: false, photoId: ''
  }
  return draft
}

export function checkedDate(s: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) {
    return false
  }
  const d: Date = new Date(s + 'T12:00:00')
  return !Number.isNaN(d.getTime()) && localDate(d) === s
}

export function validate(draft: Draft): string {
  if (draft.body.trim().length === 0 && draft.photoId.length === 0) {
    return '写一点正文或添加图片，空白档案不能保存。'
  }
  if (draft.body.trim().length > 1200 || draft.title.trim().length > 48 || draft.tags.trim().length > 80) {
    return '正文最多 1200 字，标题 48 字，标签 80 字。'
  }
  if (!checkedDate(draft.date.trim()) || !/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(draft.time.trim())) {
    return '请输入有效日期和时间，例如 2026-12-18、09:30。'
  }
  if (!draft.mood.trim() || draft.mood.length > 10 || WEATHER.indexOf(draft.weather) < 0) {
    return '请选择心情和天气。'
  }
  return ''
}

export function applyDraft(book: Notebook, editId: string, newId: string, draft: Draft): Notebook {
  const problem: string = validate(draft)
  if (problem.length > 0) {
    throw new Error(problem)
  }
  const existing: number = book.diaries.findIndex((item: Diary): boolean => item.id === editId)
  const isNew: boolean = editId.length === 0
  if (isNew && (book.diaries.length + book.privateEntries.length >= MAX_DIARIES || newId.length === 0 ||
    book.diaries.some((item: Diary): boolean => item.id === newId))) {
    throw new Error('最多存 500 篇，或新记录编号已被占用。')
  }
  if (!isNew && existing < 0) {
    throw new Error('没有找到待编辑的档案。')
  }
  const entry: Diary = {
    id: isNew ? newId : editId,
    title: draft.title.trim() || '无题档案',
    body: draft.body.trim(), mood: draft.mood, weather: draft.weather,
    tags: draft.tags.trim(), date: draft.date.trim(), time: draft.time.trim(), favorite: draft.favorite, photoId: draft.photoId
  }
  const entries: Diary[] = book.diaries.slice()
  if (isNew) {
    entries.push(entry)
  } else {
    entries[existing] = entry
  }
  const next: Notebook = cloneBook(book)
  next.diaries = entries
  next.created += isNew ? 1 : 0
  return next
}

export function removeEntry(book: Notebook, id: string): Notebook {
  const next: Notebook = cloneBook(book)
  next.diaries = book.diaries.filter((item: Diary): boolean => item.id !== id)
  return next
}

// A local warning only: identical text may be intentional. Do not inspect
// private entries or block the user's choice to keep a second record.
export function hasMatchingPublicBody(book: Notebook, body: string): boolean {
  const text = body.trim()
  return !!text && book.diaries.some((entry: Diary): boolean => entry.body.trim() === text)
}

export function visibleEntries(book: Notebook, query: string, favoritesOnly: boolean): Diary[] {
  const key: string = query.trim().toLowerCase()
  return book.diaries.filter((item: Diary): boolean => {
    if (favoritesOnly && !item.favorite) {
      return false
    }
    return (item.title + ' ' + item.body + ' ' + item.tags + ' ' + item.mood)
      .toLowerCase().indexOf(key) >= 0
  }).sort((a: Diary, b: Diary): number => {
    return (b.date + b.time + b.id).localeCompare(a.date + a.time + a.id)
  })
}

function validRecord(d: Diary): boolean {
  return d !== null && typeof d === 'object' && typeof d.id === 'string' && d.id.length > 0 &&
    typeof d.title === 'string' && typeof d.body === 'string' && typeof d.mood === 'string' &&
    typeof d.weather === 'string' && typeof d.tags === 'string' && typeof d.date === 'string' &&
    typeof d.time === 'string' && typeof d.favorite === 'boolean' && typeof d.photoId === 'string'
}

export function decodeBook(raw: string): Notebook {
  if (raw.length === 0) {
    return emptyNotebook()
  }
  const parsed: Notebook = JSON.parse(raw) as Notebook
  if (!parsed || parsed.schema !== 1 || !Array.isArray(parsed.diaries) || !Array.isArray(parsed.privateEntries) ||
    parsed.diaries.length + parsed.privateEntries.length > MAX_DIARIES || !Number.isSafeInteger(parsed.created) ||
    typeof parsed.nickname !== 'string' || typeof parsed.keeper !== 'string' ||
    !Number.isSafeInteger(parsed.taskXp) || !Number.isSafeInteger(parsed.earnedToday) ||
    parsed.taskXp < 0 || parsed.earnedToday < 0 || typeof parsed.rewardDay !== 'string' ||
    typeof parsed.bonusDay !== 'string' || !Array.isArray(parsed.tasks) || parsed.tasks.length > 80 ||
    !parsed.tasks.every((t: DailyTask): boolean => t !== null && typeof t.id === 'string' &&
      typeof t.label === 'string' && typeof t.repeat === 'boolean' && typeof t.addedOn === 'string' &&
      typeof t.doneOn === 'string' && typeof t.rewardedOn === 'string') ||
    parsed.created < parsed.diaries.length + parsed.privateEntries.length || !parsed.diaries.every(validRecord) ||
    !parsed.privateEntries.every((item: PrivateEntry): boolean => item !== null && typeof item.id === 'string' &&
      item.id.length > 0 && typeof item.sealed === 'string' && item.sealed.length > 0) ||
    new Set<string>(parsed.diaries.map((item: Diary): string => item.id)
      .concat(parsed.privateEntries.map((item: PrivateEntry): string => item.id))).size !==
        parsed.diaries.length + parsed.privateEntries.length) {
    throw new Error('本地档案格式异常，请保留原数据，不要覆盖。')
  }
  if (parsed.history === undefined) { parsed.history = [] }
  if (!Array.isArray(parsed.history) || !parsed.history.every((d: DailyProgress): boolean =>
    !!d && checkedDate(d.day) && Number.isInteger(d.done) && d.done >= 0 && Number.isInteger(d.total) && d.total >= d.done)) {
    throw new Error('任务统计记录损坏。')
  }
  if (parsed.bin === undefined) { parsed.bin = [] }
  if (parsed.letters === undefined) { parsed.letters = [] }
  if (!Array.isArray(parsed.bin) || !Array.isArray(parsed.letters) ||
    !parsed.bin.every((b: BinItem): boolean => !!b && typeof b.id === 'string' && Number.isSafeInteger(b.expires) &&
      typeof b.locked === 'boolean' && typeof b.data === 'string') ||
    !parsed.letters.every((l: Letter): boolean => !!l && checkedDate(l.due) && typeof l.id === 'string' && typeof l.text === 'string')) {
    throw new Error('信箱或回收站数据异常，未覆盖原档。')
  }
  if (parsed.rewardedLabels === undefined) {
    parsed.rewardedLabels = parsed.tasks.filter((task: DailyTask): boolean =>
      parsed.rewardDay !== '' && task.rewardedOn === parsed.rewardDay).map((task: DailyTask): string => task.label)
  } else if (!Array.isArray(parsed.rewardedLabels) ||
    !parsed.rewardedLabels.every((label: string): boolean => typeof label === 'string')) {
    throw new Error('任务奖励记录格式异常，请保留原数据。')
  }
  return parsed
}


export function putPrivate(book: Notebook, id: string, sealed: string, replace: boolean): Notebook {
  if (!id || !sealed) {
    throw new Error('无法保存空的私密记录。')
  }
  const entries: PrivateEntry[] = book.privateEntries.slice()
  const i: number = entries.findIndex((item: PrivateEntry): boolean => item.id === id)
  const item: PrivateEntry = { id: id, sealed: sealed }
  if (replace && i >= 0) {
    entries[i] = item
  } else {
    if (replace || i >= 0 || book.diaries.length + entries.length >= MAX_DIARIES ||
      book.diaries.some((d: Diary): boolean => d.id === id)) {
      throw new Error('无法保存此私密记录。')
    }
    entries.push(item)
  }
  const next: Notebook = cloneBook(book)
  next.privateEntries = entries
  next.created += replace ? 0 : 1
  return next
}

export function movePrivacy(book: Notebook, entry: Diary, sealed: string): Notebook {
  const next: Notebook = cloneBook(book)
  if (sealed.length > 0) {
    next.diaries = book.diaries.filter((d: Diary): boolean => d.id !== entry.id)
    if (next.diaries.length === book.diaries.length) {
      throw new Error('原档案已变更。')
    }
    next.privateEntries = book.privateEntries.concat([{ id: entry.id, sealed: sealed }])
  } else {
    next.privateEntries = book.privateEntries.filter((d: PrivateEntry): boolean => d.id !== entry.id)
    if (next.privateEntries.length === book.privateEntries.length) {
      throw new Error('原档案已变更。')
    }
    next.diaries = book.diaries.concat([entry])
  }
  return next
}

export function removePrivate(book: Notebook, id: string): Notebook {
  const next: Notebook = cloneBook(book)
  next.privateEntries = book.privateEntries.filter((item: PrivateEntry): boolean => item.id !== id)
  return next
}

export function decodePrivate(raw: string, expectedId: string): Diary {
  const d: Diary = JSON.parse(raw) as Diary
  if (!validRecord(d) || d.id !== expectedId) {
    throw new Error('私密档案内容格式不正确。')
  }
  return d
}

export function cloneBook(book: Notebook): Notebook {
  const next: Notebook = {
    schema: 1, history: book.history.slice(), bin: book.bin.slice(), letters: book.letters.slice(), created: book.created, diaries: book.diaries, privateEntries: book.privateEntries,
    nickname: book.nickname, keeper: book.keeper, tasks: book.tasks, taskXp: book.taskXp,
    rewardDay: book.rewardDay, earnedToday: book.earnedToday, bonusDay: book.bonusDay,
    rewardedLabels: book.rewardedLabels.slice()
  }
  return next
}

export function saveProfile(book: Notebook, nickname: string, keeper: string): Notebook {
  const name: string = nickname.trim()
  const companion: string = keeper.trim()
  if (!name || !companion || name.length > 18 || companion.length > 18) {
    throw new Error('昵称和管理员名都须填写，最多 18 字。')
  }
  const next: Notebook = cloneBook(book)
  next.nickname = name
  next.keeper = companion
  return next
}

export function tasksForDay(book: Notebook, today: string): DailyTask[] {
  return book.tasks.filter((t: DailyTask): boolean => t.repeat || t.addedOn === today)
}

export function saveTask(book: Notebook, editId: string, newId: string, label: string,
  repeat: boolean, today: string): Notebook {
  const title: string = label.trim()
  if (!title || title.length > MAX_TASK_LABEL_LENGTH) {
    throw new Error('任务名称不能为空，最多 ' + MAX_TASK_LABEL_LENGTH + ' 字。')
  }
  const next: Notebook = cloneBook(book)
  const old: DailyTask | undefined = book.tasks.find((t: DailyTask): boolean => t.id === editId)
  if (editId.length > 0 && old === undefined) {
    throw new Error('没有找到这个任务。')
  }
  if (book.tasks.some((t: DailyTask): boolean => t.id !== editId && t.label === title &&
      (t.repeat || t.addedOn === today))) {
    throw new Error('今天已存在同名任务。')
  }
  const task: DailyTask = {
    id: old === undefined ? newId : old.id, label: title, repeat: repeat,
    addedOn: old === undefined || (old.repeat && !repeat) ? today : old.addedOn,
    doneOn: old === undefined ? '' : old.doneOn,
    rewardedOn: old === undefined ? '' : old.rewardedOn
  }
  const retained: DailyTask[] = book.tasks.filter((t: DailyTask): boolean =>
    t.id !== editId && (t.repeat || t.addedOn === today))
  if (retained.length >= 80) {
    throw new Error('任务数量已达上限。')
  }
  next.tasks = retained.concat([task])
  return next
}

export function deleteTask(book: Notebook, id: string): Notebook {
  const next: Notebook = cloneBook(book)
  next.tasks = book.tasks.filter((t: DailyTask): boolean => t.id !== id)
  return next
}

export function toggleTask(book: Notebook, id: string, today: string): Notebook {
  const next: Notebook = cloneBook(book)
  const old: DailyTask | undefined = tasksForDay(book, today).find((t: DailyTask): boolean => t.id === id)
  if (old === undefined) {
    throw new Error('今天无需完成这个任务。')
  }
  if (next.rewardDay !== today) {
    next.rewardDay = today
    next.earnedToday = 0
    next.rewardedLabels = []
  }
  const completed: boolean = old.doneOn !== today
  const eligible: boolean = completed && old.rewardedOn !== today && !next.rewardedLabels.includes(old.label)
  const reward: number = eligible ? Math.min(10, Math.max(0, 65 - next.earnedToday)) : 0
  if (reward > 0) {
    next.rewardedLabels.push(old.label)
  }
  const task: DailyTask = {
    id: old.id, label: old.label, repeat: old.repeat, addedOn: old.addedOn,
    doneOn: completed ? today : '', rewardedOn: completed ? today : old.rewardedOn
  }
  next.tasks = book.tasks.map((t: DailyTask): DailyTask => t.id === old.id ? task : t)
  next.earnedToday += reward
  next.taskXp += reward
  if (completed && next.bonusDay !== today &&
      tasksForDay(next, today).every((t: DailyTask): boolean => t.doneOn === today)) {
    next.taskXp += 15
    next.bonusDay = today
  }
  return next
}

export function nextMonth(value: string, direction: number): string {
  const year: number = Number(value.slice(0, 4))
  const month: number = Number(value.slice(5, 7))
  return localDate(new Date(year, month - 1 + direction, 1, 12)).slice(0, 7)
}

export function calendarCells(value: string): string[] {
  const year: number = Number(value.slice(0, 4))
  const month: number = Number(value.slice(5, 7))
  const first: Date = new Date(year, month - 1, 1, 12)
  const days: number = new Date(year, month, 0, 12).getDate()
  const cells: string[] = []
  for (let i: number = 0; i < first.getDay(); i++) {
    cells.push('')
  }
  for (let i: number = 1; i <= days; i++) {
    cells.push(value + '-' + pad(i))
  }
  while (cells.length % 7 !== 0) {
    cells.push('')
  }
  return cells
}

export function publicDays(book: Notebook): number {
  return new Set<string>(book.diaries.map((d: Diary): string => d.date)).size
}

export function publicStreak3(book: Notebook): boolean {
  const days: Set<string> = new Set<string>(book.diaries.map((d: Diary): string => d.date))
  return book.diaries.some((d: Diary): boolean => {
    const day: Date = new Date(d.date + 'T12:00:00')
    day.setDate(day.getDate() - 1)
    const yesterday: boolean = days.has(localDate(day))
    day.setDate(day.getDate() - 1)
    return yesterday && days.has(localDate(day))
  })
}

export function recycle(book: Notebook, id: string, now: number): Notebook {
  const ordinary = book.diaries.find((d: Diary): boolean => d.id === id)
  const hidden = book.privateEntries.find((d: PrivateEntry): boolean => d.id === id)
  if (!ordinary && !hidden) { throw new Error('原记录不存在') }
  const next = hidden ? removePrivate(book, id) : removeEntry(book, id)
  next.bin.push({ id: id, expires: now + 30 * 86400000, locked: !!hidden,
    data: hidden ? hidden.sealed : JSON.stringify(ordinary) })
  return next
}

export function restoreRecord(book: Notebook, id: string, now: number): Notebook {
  const item = book.bin.find((b: BinItem): boolean => b.id === id)
  if (!item || item.expires <= now || book.diaries.length + book.privateEntries.length >= MAX_DIARIES) {
    throw new Error('记录已过期或档案已满。')
  }
  const next = cloneBook(book)
  if (item.locked) {
    next.privateEntries = book.privateEntries.concat([{ id: id, sealed: item.data }])
  } else {
    next.diaries = book.diaries.concat([decodePrivate(item.data, id)])
  }
  next.bin = next.bin.filter((b: BinItem): boolean => b.id !== id)
  return decodeBook(JSON.stringify(next))
}

export function photos(ids: string): string[] {
  return ids ? ids.split(',') : []
}

export function shiftDay(day: string, offset: number): string {
  const d = new Date(day + 'T12:00:00')
  d.setDate(d.getDate() + offset)
  return localDate(d)
}

export function streak(book: Notebook, day: string): number {
  const dates = new Set<string>(book.diaries.map((d: Diary): string => d.date))
  let n: number = 0
  while (dates.has(shiftDay(day, -n))) { n++ }
  return n
}

export function weekly(book: Notebook, day: string): Diary[] {
  const start = shiftDay(day, -6)
  return book.diaries.filter((d: Diary): boolean => d.date >= start && d.date <= day)
}

export function care(book: Notebook, day: string, hour: number, previous: string, birthday: string): string {
  if (day.slice(5) === birthday) { return '生日快乐！今天这页，给你盖一颗金星。' }
  if (previous && previous <= shiftDay(day, -7)) { return '好久不见。你的位置我一直给你留着。' }
  if (hour < 6) { return '嘘，猫都睡了。写完这页就去休息吧。' }
  if ([0,1,2].every((n: number): boolean => book.diaries.some((d: Diary): boolean =>
    d.date === shiftDay(day, -n) && d.mood === '疲惫'))) { return '最近是不是太辛苦啦？今天少安排一件事吧。' }
  const tasks = tasksForDay(book, day)
  if (tasks.length && tasks.every((t: DailyTask): boolean => t.doneOn === day)) { return '任务全完成啦，给你盖个章！' }
  return streak(book, day) >= 7 ? '这一整周的回忆，我都收好啦。' : ''
}

export function recordProgress(book: Notebook, today: string): Notebook {
  const list = tasksForDay(book, today)
  const next = cloneBook(book)
  next.history = next.history.filter((p: DailyProgress): boolean => p.day !== today && p.day >= shiftDay(today, -30))
  next.history.push({ day: today, total: list.length, done: list.filter((t: DailyTask): boolean => t.doneOn === today).length })
  return next
}

export function taskReport(book: Notebook, today: string): string {
  let total: number = 0
  let done: number = 0
  let days: number = 0
  for (const d of book.history) {
    if (d.day >= shiftDay(today, -6) && d.day <= today && d.total > 0) {
      done += d.done
      total += d.total
      days++
    }
  }
  return total ? '有任务的 ' + days + ' 天 · 完成 ' + done + '/' + total + '（' + Math.round(done * 100 / total) + '%）' : '尚无任务统计'
}
