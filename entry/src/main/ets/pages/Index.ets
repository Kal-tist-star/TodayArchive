import { Companion } from './Companion'
import { common } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { preferences } from '@kit.ArkData'
import { image } from '@kit.ImageKit'
import { archiveVault, ArchiveVault } from '../privacy/ArchiveVault'
import { reminders, exportPage, exportPublicArchive } from '../model/DeviceTools'
import { updateDesk } from '../card/ArchiveCard'
import { ArchiveStore } from '../model/Store'
import { FilePayloadStore } from '../model/FilePayloadStore'
import {
  recordProgress, taskReport, BinItem, Letter, cloneBook, decodeBook, photos, recycle, restoreRecord, care, streak, shiftDay, weekly, checkedDate,
  applyDraft, calendarCells, DailyTask, decodePrivate, deleteTask, Diary, Draft, emptyNotebook, localDate, localTime,
  MOODS, newDraft, nextMonth, Notebook, period, PrivateEntry, publicDays, publicStreak3, putPrivate, removePrivate, saveProfile,
  grantRewards, RewardHistory, rewardXp, MAX_TASK_LABEL_LENGTH, movePrivacy, saveTask, tasksForDay, toggleTask,
  removeEntry, visibleEntries, WEATHER, hasMatchingPublicBody
} from '../model/Notebook'

@Extend(TextInput)
function fInput() {
  .width('100%').height(44).fontSize(14).fontColor('#513824').backgroundColor('#fff9eb')
  .border({ width: 1, color: '#cbb89b' }).borderRadius(10).padding({ left: 8, right: 8 })
}

@Extend(TextArea)
function fArea() {
  .width('100%').fontSize(14).fontColor('#513824').backgroundColor('#fff9eb')
  .border({ width: 1, color: '#cbb89b' }).borderRadius(10).padding(8)
}

@Extend(Button)
function fbtn() {
  .fontSize(13).fontColor('#513824').backgroundColor('#fff9eb').constraintSize({ minHeight: 34 })
  .border({ width: 1, color: '#e2ceb0' }).borderRadius(9)
  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
}

interface BadgeInfo {
  label: string
  rule: string
  met: boolean
}

interface FocusState {
  end: number
  total: number
  minutes: number
  task: string
  rest: boolean
  day: string
}

interface SavedDraft extends Diary {
  locked: boolean
}

interface Snapshot {
  packet: string
  ids: string[]
  stamp: string
}

@Component
struct PublicRecordThumb {
  photoId: string = ''
  @State thumb: image.PixelMap | undefined = undefined
  private gone: boolean = false

  aboutToAppear(): void { this.loadThumb() }
  aboutToDisappear(): void {
    this.gone = true
    this.thumb?.release()
    this.thumb = undefined
  }

  private async loadThumb(): Promise<void> {
    try {
      const bytes = await archiveVault.readImage(this.photoId, false)
      const content: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength) as ArrayBuffer
      const source = image.createImageSource(content)
      try {
        const info = await source.getImageInfo()
        const w = info.size.width
        const h = info.size.height
        if (w < 1 || h < 1 || w > 16000 || h > 16000 || w*h > 32000000) { return }
        const scale = Math.min(1, 160 / Math.max(w,h))
        const thumb = await source.createPixelMap({ desiredSize: { width: Math.max(1,Math.round(w*scale)),height:Math.max(1,Math.round(h*scale)) } })
        if (this.gone) { await thumb.release() } else { this.thumb = thumb }
      } finally {
        await source.release()
        bytes.fill(0)
        new Uint8Array(content).fill(0)
      }
    } catch (_) {}
  }

  build() {
    Stack() {
      if (this.thumb !== undefined) {
        Image(this.thumb).width(82).height(76).objectFit(ImageFit.Cover).borderRadius(8)
      } else {
        Image($rawfile('icons/records.png')).width(32).height(32).objectFit(ImageFit.Contain)
      }
    }.width(82).height(76).borderRadius(8).backgroundColor('#f3e6ce')
  }
}

@Entry
@Component
struct Index {
  @StorageLink('deskWrite') @Watch('tryDesk') deskWrite: boolean = false

  private tryDesk(): void {
    if (!this.ready || !this.deskWrite) { return }
    this.deskWrite = false
    if (this.working || this.view !== 0 || !this.book.nickname) { return }
    this.booted = true
    this.updateRewards()
    this.edit()
  }

  private refreshDesk(): void {
    const context = this.getUIContext().getHostContext()
    if (context && this.ready) { updateDesk(context, this.book, this.faces.indexOf(this.homeFace())) }
  }

  @State book: Notebook = emptyNotebook()
  @State ready: boolean = false
  @State loading: boolean = false
  @State contentWidth: number = 376
  @State pendingTab: number = -1
  @State working: boolean = false
  @State message: string = ''
  @State @Watch('resetPageScroll') tab: number = 0
  @State @Watch('resetPageScroll') view: number = 0
  @State editingId: string = ''
  @State selected: Diary | undefined = undefined
  @State titleText: string = ''
  @State bodyText: string = ''
  @State tagText: string = ''
  @State dateText: string = ''
  @State timeText: string = ''
  @State moodText: string = '平静'
  @State weatherText: string = '晴天'
  @State favorite: boolean = false
  @State query: string = ''
  @State onlyFavorites: boolean = false
  @State filterDate: string = ''
  @State filterMood: string = ''
  @State calendarMonth: string = localDate(new Date()).slice(0, 7)
  @State dialogueIndex: number = 0
  @State phase: number = 0
  @State today: string = localDate(new Date())
  @State taskLabel: string = ''
  @State taskId: string = ''
  @State taskRepeat: boolean = true
  @State taskDeleteId: string = ''
  @State nicknameText: string = ''
  @State keeperText: string = '星璃'
  @State profileFromMe: boolean = false
  @State dirty: boolean = false
  @State discard: boolean = false
  @State confirmDelete: boolean = false
  @State vaultReady: boolean = false
  @State pinSet: boolean = false
  @State vaultOpen: boolean = false
  @State currentPin: string = ''
  @State changingPin: boolean = false
  @State privacyAction: boolean = false
  @State confirmPublic: boolean = false
  @State pinText: string = ''
  @State pinConfirm: string = ''
  @State editPrivate: boolean = false
  @State draftLocked: boolean = false
  @State recordPrivate: boolean = false
  @State pendingPrivateId: string = ''
  @State photoIndex: number = 0
  @State zoom: number = 1
  @State decor: number = -1
  @State birthInput: string = ''
  private readonly costs: number[] = [0,5,30,80,150,300]
  private readonly decorNames: string[] = ['档案簿','盆栽','照片墙','藏书架','猫窝','星灯']
  private readonly marks: number[] = [1,3,10,30,50,100]
  private readonly papers: string[] = ['#faf0dd','#e1eee5','#fae4e0']
  @State @Watch('resetPageScroll') shelf: number = 0
  @State note: string = ''
  @State due: string = shiftDay(localDate(new Date()), 1)
  @State opened: string = ''
  @State memoryIndex: number = 0
  @State birthday: string = ''
  @State outfit: number = 0
  @State season: number = 0
  @State chosenPhase: number = -1
  private wardrobeFromProfile: boolean = false
  private readonly pageScroller: Scroller = new Scroller()

  private resetPageScroll(): void {
    try { this.pageScroller.scrollTo({ xOffset: 0, yOffset: 0 }) } catch (_) {}
  }

  private visiblePhase(): number {
    return this.chosenPhase >= 0 && this.chosenPhase <= 3 ? this.chosenPhase : this.phase
  }

  private selectScenePhase(phase: number): void {
    this.chosenPhase = phase
    this.remember('scenePhase', phase)
    this.refreshDesk()
  }

  private selectSeason(season: number): void {
    this.season = season
    this.remember('season', season)
  }
  @State paperMode: number = 0
  @State readingSize: number = 15
  @State visitsBefore: string = ''
  @State sceneText: string = ''
  @State dailyGift: string = ''
  @State focusInput: string = '25'
  @State focus: FocusState = { end: 0, minutes: 0, total: 0, rest: false, task: '', day: '' }
  @State seconds: number = 0
  @State chosenTask: string = ''
  @State alarm: string = '21:00'
  @State scheduling: boolean = false
  private refreshAlarm: boolean = false
  @State giftPoints: number = 0
  @State notices: boolean = false
  @State moodExtra: string[] = []
  private ticker: number = -1
  private readonly outfits: string[] = ['星夜斗篷', '月牙睡衣', '学院制服', '冬日围巾', '向日葵', '新春红袄']
  private readonly shelves: string[] = ['陪伴', '信箱', '专注', '回顾', '整理', '偏好']

  private openShelf(index: number): void {
    if (this.working) { return }
    this.shelf = index
    this.view = 17
    this.confirmTool = ''
    this.message = ''
    this.opened = ''
    this.sceneText = ''
  }

  private loadChoices(p: preferences.Preferences): void {
    this.birthday = p.getSync('birthday', '') as string
    this.birthInput = this.birthday
    this.decor = p.getSync('decor', -1) as number
    this.outfit = p.getSync('outfit', 0) as number
    this.season = p.getSync('season', 0) as number
    this.chosenPhase = p.getSync('scenePhase', -1) as number
    this.readingSize = p.getSync('size', 15) as number
    this.paperMode = p.getSync('theme', 0) as number
    this.giftPoints = p.getSync('giftPoints', 0) as number
    this.dailyGift = p.getSync('gift', '') as string
    this.notices = p.getSync('notices', false) as boolean
    this.alarm = p.getSync('alarm', '21:00') as string
    this.moodExtra = JSON.parse(p.getSync('moods', '[]') as string) as string[]
    this.focus = JSON.parse(p.getSync('focus', JSON.stringify(this.focus)) as string) as FocusState
    this.chosenTask = this.focus.task
    this.visitsBefore = this.rewards.visits.length ? this.rewards.visits[this.rewards.visits.length - 1] : ''
  }

  private remember(key: string, value: preferences.ValueType): void {
    try {
      if (!this.achievementPrefs) { throw new Error() }
      this.achievementPrefs.putSync(key, value)
      this.achievementPrefs.flushSync()
    } catch (_error) { this.flash('设置未保存，请稍后重试。') }
  }

  private bonds(): number {
    return this.rewards.visits.length * 5 + this.book.created * 8 + Math.min(50, this.pokeCount) +
      Math.floor(this.book.taskXp / 5) + this.focus.total + this.giftPoints
  }

  private tier(): number {
    const score: number = this.bonds()
    return score >= 1000 ? 4 : score >= 600 ? 3 : score >= 300 ? 2 : score >= 100 ? 1 : 0
  }

  private greeting(): string {
    const line = care(this.book, this.today, new Date().getHours(), this.visitsBefore, this.birthday)
    if (line) { return line }
    return ['今天的第一笔，想从哪里写起？', '你来啦，给你留了靠窗的位置。', '书签还夹在上次那一页，一起翻翻？',
      '你上次说的那些事，我可都好好收着呢。', '这间档案馆里，每一盏灯都记得你。'][this.tier()]
  }

  private seasonName(): string {
    if (this.season === 1) { return '' }
    if (this.season > 1) { return ['樱花', '流萤', '枫叶', '初雪', '新春', '中秋', '圣诞'][this.season - 2] }
    const md: string = this.today.slice(5)
    if (md === '12-25' || md === '12-24') { return '圣诞' }
    if (md === '01-01') { return '新春' }
    return ['初雪','樱花','流萤','枫叶'][Math.floor(((new Date().getMonth() + 1) % 12) / 3)]
  }

  private startFocus(rest: boolean): void {
    const mins: number = rest ? 5 : Number(this.focusInput)
    if (!Number.isInteger(mins) || mins < 1 || mins > 120) { this.flash('专注时间可选 1 到 120 分钟。'); return }
    this.focus = { end: Date.now() + mins * 60000, minutes: mins, rest: rest,
      total: this.focus.total, task: rest ? '' : this.chosenTask, day: this.today }
    this.remember('focus', JSON.stringify(this.focus))
    this.tickFocus()
  }

  private tickFocus(): void {
    if (!this.focus.end) { return }
    this.seconds = Math.max(0, Math.ceil((this.focus.end - Date.now()) / 1000))
    if (!this.seconds && !this.working && this.ready) { this.finishFocus(true) }
  }

  private finishFocus(done: boolean): void {
    const run: FocusState = this.focus
    if (!run.end) { return }
    this.focus = { end: 0, minutes: 0, total: run.total + (done && !run.rest ? run.minutes : 0),
      rest: false, task: '', day: '' }
    this.remember('focus', JSON.stringify(this.focus))
    if (done && run.day === localDate(new Date()) && run.task &&
      tasksForDay(this.book, run.day).some((t: DailyTask): boolean => t.id === run.task && t.doneOn !== run.day)) {
      this.flipTask(run.task)
    }
    this.flash(!done ? '本次计时已结束，不计入统计。' : (run.rest ? '休息结束啦。' : '这一段专注，我帮你记下啦！'))
  }

  private async sendLetter(): Promise<void> {
    if (!checkedDate(this.due) || this.due <= this.today || !this.note.trim() || this.book.letters.length >= 100) {
      this.flash('请填入正文和未来日期。信箱最多 100 封。')
      return
    }
    const next = cloneBook(this.book)
    next.letters.push({ id: this.opaqueId('l-'), due: this.due, text: this.note.trim() })
    if (await this.saveBook(next)) {
      this.note = ''
      this.flash('信已封好，到约定的日子再拆。')
    }
  }

  private async removeLetter(id: string): Promise<void> {
    const next = cloneBook(this.book)
    next.letters = next.letters.filter((l: Letter): boolean => l.id !== id)
    if (await this.saveBook(next)) { this.confirmTool = '' }
  }

  private memories(): Diary[] {
    return this.publicEntries().filter((d: Diary): boolean => d.date < this.today)
  }

  private weeklySummary(): string {
    const list: Diary[] = weekly(this.book, this.today)
    const monthWords = this.book.diaries.filter((d: Diary): boolean => d.date.slice(0, 7) === this.today.slice(0, 7))
      .reduce((sum: number, d: Diary): number => sum + d.body.length, 0)
    const words: number = list.reduce((n: number, d: Diary): number => n + d.body.length, 0)
    const tags: string[] = []
    list.forEach((d: Diary): void => {
      d.tags.split(/[,，、\s]+/).forEach((t: string): void => { if (t) { tags.push(t) } })
    })
    let label: string = ''
    let count: number = 0
    tags.forEach((t: string): void => {
      const n: number = tags.filter((x: string): boolean => x === t).length
      if (n > count) { count = n; label = t }
    })
    return '最近七天 · ' + list.length + ' 篇　' + words + ' 字\n' +
      '连续记录 ' + streak(this.book, this.today) + ' 天　高频标签 ' + (label || '暂无') + '\n本月共 ' + monthWords + ' 字\n' + taskReport(this.book, this.today)
  }

  private dayMood(day: string): string {
    const list: Diary[] = this.book.diaries.filter((d: Diary): boolean => d.date === day)
    return list.length ? list[list.length - 1].mood : ''
  }

  private moodColor(day: string): string {
    const mood: string = this.dayMood(day)
    if (!mood) { return '#fff9eb' }
    const index: number = MOODS.indexOf(mood)
    return index < 0 ? '#ecd5aa' : ['#f8d686','#c5dabf','#f6b894','#c3d4e6','#e9a093','#d1c7dc','#dfbfa3','#d8d5cd'][index]
  }

  private moods(): string[] {
    const list = MOODS.concat(this.moodExtra)
    if (this.view === 1 && this.moodText && !list.includes(this.moodText)) { list.push(this.moodText) }
    this.book.diaries.forEach((d: Diary): void => { if (!list.includes(d.mood)) { list.push(d.mood) } })
    return list
  }

  private template(index: number): void {
    const lines: string[] = ['今天学到了什么？\n\n还想弄懂的问题：\n\n下一步：', '今天做成的一件事：\n\n下次想改变什么？',
      '今天想感谢谁？\n\n那一刻我感到：', '如果今天有一种颜色，它会是什么？', '今天路过的地方，哪里让你停下了脚步？',
      '今天听见了哪句想记住的话？', '明天醒来最期待什么？']
    const line: string = lines[index < 3 ? index : 3 + Math.floor(Math.random() * (lines.length - 3))]
    if (this.bodyText.length + line.length + 2 > 1200) { this.message = '剩余字数不够，请先整理正文。'; return }
    this.bodyText += (this.bodyText ? '\n\n' : '') + line
    this.changed()
  }
  private async exportCurrent(): Promise<void> {
    if (this.recordPrivate || !this.selected || this.working) { return }
    this.working = true
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      if (await exportPage(context, this.selected)) { this.flash('已导出文字版 Markdown。') }
    } catch (_err) {
      this.flash('未导出，请检查文件位置或重新选择。')
    } finally { this.working = false }
  }

  private async exportAllPublic(): Promise<void> {
    if (this.working || !this.ready || this.confirmTool !== 'exportAll' || !this.book.diaries.length) { return }
    this.working = true
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      if (await exportPublicArchive(context, this.book)) { this.flash('已导出公开记录的文字版。') }
    } catch (_error) {
      this.flash('导出未完成。原有档案没有改变。')
    } finally {
      this.working = false
      this.confirmTool = ''
    }
  }

  private async schedule(enable: boolean = true): Promise<void> {
    if (this.scheduling) { this.refreshAlarm = true; return }
    if (enable && !/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(this.alarm)) {
      this.flash('请填写 24 小时制时间，例如 21:00。')
      return
    }
    this.scheduling = true
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      await reminders(context, enable, this.alarm, this.book)
      this.notices = enable
      this.remember('alarm', this.alarm)
      this.remember('notices', enable)
      if (this.view === 17 && this.shelf === 5) { this.flash(enable ? '已交给系统提醒。' : '已关闭全部提醒。') }
    } catch (_err) {
      if (enable) { this.notices = false; this.remember('notices', false) }
      this.flash('提醒设置未完成，请检查通知权限和设备支持。')
    } finally {
      this.scheduling = false
      if (this.refreshAlarm && this.notices) { this.refreshAlarm = false; this.schedule() }
    }
  }

  private async expireTrash(): Promise<void> {
    if (this.working || !this.store || !this.ready) { return }
    const now = Date.now()
    const expired = this.book.bin.filter((b: BinItem): boolean => b.expires <= now)
    if (expired.length === 0) { return }
    const next = cloneBook(this.book)
    next.bin = next.bin.filter((b: BinItem): boolean => b.expires > now)
    if (await this.saveBook(next)) {
      for (const b of expired) {
        try {
          const data = b.locked ? await this.vault.openText(b.id, b.data) : b.data
          await this.releasePhotos(decodePrivate(data, b.id).photoId, b.locked)
        } catch (_cleanup) {
          // Locked attachments remain encrypted when the corresponding key is unavailable.
        }
      }
    }
  }

  private async setMood(): Promise<void> {
    const name: string = this.customMood.trim()
    if (!name || name.length > 10) { this.message = '心情需要 1 至 10 个字。'; return }
    this.moodText = name
    this.customMood = ''
    this.changed()
  }
  @State quickText: string = ''
  @State editorMore: boolean = false
  @State chatDraftNotice: boolean = false
  @State hasDraft: boolean = false
  @State backupTime: string = ''
  @State confirmTool: string = ''
  @State resumeAction: string = ''
  @State customMood: string = ''
  private backupIds: string[] = []
  private backupStore?: FilePayloadStore
  private backupUnreadable: boolean = false
  private draftTimer: number = -1
  private draftSerial: number = 0

  private changed(): void {
    this.dirty = true
    clearTimeout(this.draftTimer)
    const serial: number = ++this.draftSerial
    this.draftTimer = setTimeout((): void => { this.cacheDraft(serial) }, 380)
  }

  private async cacheDraft(serial: number): Promise<void> {
    const prefs = this.achievementPrefs
    if (!prefs || !this.vaultReady || this.view !== 1 || !this.dirty || serial !== this.draftSerial) { return }
    const draft: SavedDraft = {
      id: this.editingId, locked: this.editPrivate, title: this.titleText, body: this.bodyText, tags: this.tagText,
      date: this.dateText, time: this.timeText, mood: this.moodText, weather: this.weatherText,
      favorite: this.favorite, photoId: this.attachmentId
    }
    try {
      const packet = await this.vault.wrapLocal('draft', JSON.stringify(draft))
      if (serial !== this.draftSerial) { return }
      prefs.putSync('draft.v2', packet)
      this.hasDraft = true
      await prefs.flush()
    } catch (_err) {
      this.message = '自动暂存失败，请先手动保存。'
    }
  }

  private clearDraft(): void {
    clearTimeout(this.draftTimer)
    this.draftSerial++
    try {
      this.achievementPrefs?.deleteSync('draft.v2')
      this.achievementPrefs?.flushSync()
      this.hasDraft = false
      this.releasePhotos(this.pendingPhotos.join(','), false).catch(() => {})
    } catch (_err) {
      this.flash('草稿未能清理，请重试。')
    }
  }

  private async readDraft(): Promise<SavedDraft> {
    const packet = this.achievementPrefs?.getSync('draft.v2', '')
    if (typeof packet !== 'string' || !packet) { throw new Error('没有可恢复的草稿。') }
    return JSON.parse(await this.vault.unwrapLocal('draft', packet)) as SavedDraft
  }

  private async tool(action: string): Promise<void> {
    if (this.working) { return }
    if (!this.store || !this.achievementPrefs || !this.vaultReady) { this.flash('本机存储或系统密钥不可用。'); return }
    if (this.pinSet && !this.vault.isUnlocked()) {
      this.resumeAction = action
      this.message = ''
      this.view = 16
      return
    }
    const rev = this.generation
    this.working = true
    try {
      if (action === 'resume' || action === 'drop') {
        const d = await this.readDraft()
        if (rev !== this.generation) { return }
        const pending = photos(d.photoId).filter((id: string): boolean => id.startsWith('tmp-'))
        if (action === 'drop') {
          this.pendingPhotos = pending
          this.clearDraft()
          this.pendingPhotos = []
          this.confirmTool = ''
          return
        }
        this.selected = undefined
        if (d.id) {
          const entry = this.book.privateEntries.find((p: PrivateEntry): boolean => p.id === d.id)
          this.selected = entry ? decodePrivate(await this.vault.openText(d.id, entry.sealed), d.id) :
            this.book.diaries.find((x: Diary): boolean => x.id === d.id)
          if (!this.selected || !!entry !== d.locked) { throw new Error('原档案已改变，请先恢复原记录。') }
        }
        this.recordPrivate = d.locked && !!d.id
        this.editPrivate = d.locked
        this.editingId = d.id
        this.bodyText = d.body
        this.titleText = d.title
        this.tagText = d.tags
        this.dateText = d.date
        this.timeText = d.time
        this.moodText = d.mood
        this.weatherText = d.weather
        this.favorite = d.favorite
        this.attachmentId = d.photoId
        this.pendingPhotos = pending
        this.dirty = true
        this.view = 1
      } else if (action === 'backup') {
        const ids: string[] = []
        for (const d of this.book.diaries) { ids.push(...photos(d.photoId)) }
        for (const p of this.book.privateEntries) {
          ids.push(...photos(decodePrivate(await this.vault.openText(p.id, p.sealed), p.id).photoId))
        }
        const copy = cloneBook(this.book)
        copy.bin = []
        const packet = await this.vault.wrapLocal('backup', JSON.stringify(copy))
        if (rev !== this.generation) { return }
        const stamp = localDate(new Date()) + ' ' + localTime(new Date())
        const snapshot: Snapshot = { packet: packet, ids: ids, stamp: stamp }
        if (!this.backupStore) { throw new Error('本机快照存储不可用。') }
        await this.backupStore.write(JSON.stringify(snapshot),
          (): boolean => rev === this.generation && (!this.pinSet || this.vault.isUnlocked()))
        this.backupIds = ids
        this.backupUnreadable = false
        this.backupTime = stamp
        this.flash('本机快照已保存。')
      } else if (action === 'clearBackup') {
        if (!this.backupStore) { throw new Error('本机快照存储不可用。') }
        await this.backupStore.write('', (): boolean => rev === this.generation && (!this.pinSet || this.vault.isUnlocked()))
        this.backupIds = []
        this.backupUnreadable = false
        this.backupTime = ''
        this.flash('已清除本机快照，当前档案不变。')
      } else if (action === 'restore') {
        const raw = await this.backupStore?.read()
        if (!raw) { throw new Error('未找到备份。') }
        const snapshot = JSON.parse(raw) as Snapshot
        const next = decodeBook(await this.vault.unwrapLocal('backup', snapshot.packet))
        for (const d of next.diaries) {
          for (const id of photos(d.photoId)) { (await this.vault.readImage(id, false)).fill(0) }
        }
        for (const p of next.privateEntries) {
          const d = decodePrivate(await this.vault.openText(p.id, p.sealed), p.id)
          for (const id of photos(d.photoId)) { (await this.vault.readImage(id, true)).fill(0) }
        }
        if (rev !== this.generation) { return }
        await this.store.write(next, (): boolean => rev === this.generation && (!this.pinSet || this.vault.isUnlocked()))
        this.book = next
        this.refreshDesk()
        this.updateRewards()
        if (this.notices) { this.schedule() }
        this.flash('已恢复快照。')
      } else {
        const id = action.slice(1)
        const item = this.book.bin.find((b: BinItem): boolean => b.id === id)
        if (!item) { return }
        if (action.startsWith('+')) {
          const next = restoreRecord(this.book, id, Date.now())
          await this.store.write(next)
          this.book = next
          this.refreshDesk()
          this.flash('已恢复到时光手账。')
        } else {
          const record = decodePrivate(item.locked ? await this.vault.openText(id, item.data) : item.data, id)
          const next = cloneBook(this.book)
          next.bin = next.bin.filter((b: BinItem): boolean => b.id !== id)
          await this.store.write(next)
          this.book = next
          this.refreshDesk()
          await this.releasePhotos(record.photoId, item.locked)
          this.flash('已永久移出回收站。')
        }
      }
    } catch (error) {
      this.flash(error instanceof Error ? error.message : '操作失败，请检查本机存储。')
    } finally {
      this.confirmTool = ''
      this.working = false
    }
  }

  @State displayedPhoto: image.PixelMap | undefined = undefined
  @State @Watch('resetPageScroll') badgeOpen: number = -1
  @State booted: boolean = false
  @State rewards: RewardHistory = { visits: [], badges: [] }
  @State pokeCount: number = 0
  @State sessionPokes: number = 0
  private achievementPrefs?: preferences.Preferences
  @State showPokedFace: boolean = false
  private messageTimer: number = -1
  private vault: ArchiveVault = archiveVault
  @State attachmentId: string = ''
  private pendingPhotos: string[] = []
  private picking: boolean = false
  private detailSource: number = 0
  private searchFromCalendar: boolean = false
  private draftRevision: number = 0
  private sessionTimer: number = -1
  private generation: number = 0
  private store?: ArchiveStore
  private timer: number = -1
  private readonly serif: string = 'ArchiveHand'
  private readonly ink: string = '#513824'
  private readonly muted: string = '#78664e'
  private readonly paper: string = '#faf0dd'
  private readonly green: string = '#687a4c'
  private readonly flags: string[] = ['清晨', '午后', '黄昏', '深夜']
  private readonly faces: string[] = ['正常', '开心', '傲娇', '鼓脸', '害羞', '困倦', '惊讶', '关心', '无语', '阿巴阿巴']

  aboutToAppear(): void {
    try {
      this.getUIContext().getFont().registerFont({
        familyName: this.serif,
        familySrc: $rawfile('replica/ArchiveHand.ttf')
      })
    } catch (_fontError) {
      // Typography is optional; local storage initialization is not.
    }
    this.phase = period(new Date())
    this.timer = setInterval((): void => {
      const oldDay = this.today
      this.phase = period(new Date())
      this.today = localDate(new Date())
      if (oldDay !== this.today) {
        this.refreshDesk()
        this.expireTrash()
        if (this.notices) { this.schedule() }
      }
      if (!this.rewards.visits.includes(this.today)) {
        this.updateRewards()
      }
      if (this.vaultOpen && !this.vault.isUnlocked()) {
        this.relock()
      }
    }, 15000)
    this.ticker = setInterval((): void => { this.tickFocus() }, 1000)
    this.load()
  }

  private watchSession(): void {
    clearTimeout(this.sessionTimer)
    this.sessionTimer = setTimeout((): void => {
      if (this.vaultOpen && !this.vault.isUnlocked()) {
        this.relock()
      }
    }, this.vault.remainingSessionMs())
  }

  onPageShow(): void {
    if (this.vaultOpen && !this.vault.isUnlocked()) {
      this.relock()
    }
    this.phase = period(new Date())
    this.today = localDate(new Date())
    this.tickFocus()
    this.updateRewards()
    this.refreshDesk()
  }

  onPageHide(): void {
    if (this.view === 1 && this.dirty) { this.cacheDraft(++this.draftSerial) }
    this.relock()
  }

  private relock(): void {
    if (this.view === 18) { this.closeView() }
    clearTimeout(this.sessionTimer)
    if (this.view === 1 && this.editPrivate && this.vaultOpen) {
      // The encrypted checkpoint is independent of the locked editor.
      this.draftLocked = true
      this.message = ''
    }
    this.vault.lock()
    this.vaultOpen = false
    this.clearPinInputs()
    this.generation++
    if (this.recordPrivate && this.view === 2) {
      this.closeView()
    }
  }

  aboutToDisappear(): void {
    clearInterval(this.ticker)
    this.onPageHide()
    if (this.view === 1 && this.editPrivate) {
      this.closeView()
    }
    if (this.timer >= 0) {
      clearInterval(this.timer)
    }
    if (this.messageTimer >= 0) {
      clearTimeout(this.messageTimer)
      this.messageTimer = -1
    }
  }

  private flash(text: string): void {
    this.message = text
    if (this.messageTimer >= 0) {
      clearTimeout(this.messageTimer)
    }
    this.messageTimer = setTimeout((): void => {
      this.message = ''
      this.messageTimer = -1
    }, 3000)
  }

  private poke(): void {
    this.sessionPokes++
    this.pokeCount++
    this.showPokedFace = true
    this.flash(this.sessionPokes % 5 === 0 ? '「再戳就要收手续费了！」' : '「找我干嘛？」')
    this.persistPokes()
    this.refreshDesk()
    if (this.pokeCount === 50) {
      this.updateRewards()
    }
  }

  private async persistPokes(): Promise<void> {
    const prefs: preferences.Preferences | undefined = this.achievementPrefs
    if (prefs === undefined) {
      this.flash('累计点击次数暂时无法保存。')
      return
    }
    try {
      prefs.putSync('pokeCount', this.pokeCount)
      await prefs.flush()
    } catch (_error) {
      this.flash('累计点击次数未保存，请重试。')
    }
  }

  private homeFace(): string {
    if (this.showPokedFace) {
      if (this.sessionPokes % 10 === 0) {
        return '阿巴阿巴'
      }
      if (this.sessionPokes % 5 === 0) {
        return '鼓脸'
      }
      return '傲娇'
    }
    return this.visiblePhase() === 3 ? '困倦' : '正常'
  }

  private dialogueFace(): string {
    const expressions: string[] = ['正常', '开心', '关心', '惊讶', '开心', '正常', '害羞', '关心']
    return expressions[this.dialogueIndex] || '正常'
  }

  private chatLine(): string {
    const lines: string[] = ['来找我啦？我可没有一直等你。', '开心的事就写下来吧，我会替你好好收着。',
      '今天不催你。坐一会儿也算正事。', '你、你干什么啦！我可是堂堂档案管理员！',
      '好吧，从前有一本只记普通好日子的书。', '知道啦，下次提前打声招呼。',
      '又来！……好吧，只许再摸这一下。发卡歪了，你得帮我扶好。',
      '没生气啦。就是突然被摸了头，吓了一跳。下次先问我，好吗？']
    const i: number = this.dialogueIndex >= 0 && this.dialogueIndex < lines.length ? this.dialogueIndex : 0
    return lines[i]
  }

  onBackPress(): boolean {
    if (!this.booted) {
      return false
    }
    if (this.view === 0 && this.tab === 2 && this.badgeOpen >= 0) {
      this.badgeOpen = -1
      return true
    }
    if (this.view === 5 && !this.profileFromMe && this.book.nickname.length === 0) {
      return true
    }
    if (this.view > 0 || this.tab > 0) {
      this.back()
      return true
    }
    return this.working
  }

  private async load(): Promise<void> {
    if (this.loading) {
      return
    }
    this.loading = true
    this.ready = false
    this.message = ''
    try {
      const context: common.Context | undefined = this.getUIContext().getHostContext()
      if (context === undefined) {
        this.message = '没有获取到应用上下文。请在模拟器中运行。'
        return
      }
      const store: ArchiveStore = await ArchiveStore.open(context)
      this.book = await store.read()
      this.store = store
      try {
        const prefs: preferences.Preferences = await preferences.getPreferences(context, { name: 'today_achievements' })
        const count: preferences.ValueType = prefs.getSync('pokeCount', 0)
        if (typeof count === 'number' && Number.isSafeInteger(count) && count >= 0) {
          this.pokeCount = count
          const raw: preferences.ValueType = prefs.getSync('rewards.v1', '')
          if (typeof raw === 'string' && raw) {
            const saved: RewardHistory = JSON.parse(raw) as RewardHistory
            if (!Array.isArray(saved.visits) || !Array.isArray(saved.badges) ||
              !saved.visits.every((day: string): boolean => typeof day === 'string') ||
              !saved.badges.every((id: number): boolean => Number.isInteger(id) && id >= 0 && id < 8)) {
              throw new Error('奖励记录格式异常。')
            }
            this.rewards = saved
          }
          this.achievementPrefs = prefs
          this.loadChoices(prefs)
          this.hasDraft = prefs.hasSync('draft.v2')
          try {
            this.backupStore = await FilePayloadStore.open(context, prefs, 'backup.v2', 'backup',
              (raw: string): void => {
                if (!raw) { return }
                const snapshot = JSON.parse(raw) as Snapshot
                if (!snapshot || typeof snapshot.stamp !== 'string' || typeof snapshot.packet !== 'string' ||
                  !Array.isArray(snapshot.ids) || !snapshot.ids.every((id: string): boolean => typeof id === 'string')) {
                  throw new Error('快照格式异常')
                }
              })
            const backup = await this.backupStore.read()
            if (backup) {
              const snapshot = JSON.parse(backup) as Snapshot
              this.backupTime = snapshot.stamp
              this.backupIds = snapshot.ids
            }
            this.backupUnreadable = false
          } catch (_snapshotError) {
            this.backupStore = undefined
            this.backupUnreadable = true
            this.message = '本机快照无法读取，暂时保留关联附件。'
          }
        }
      } catch (_error) {
        this.achievementPrefs = undefined
      }
      this.ready = true
      try {
        await this.vault.initialize(context)
        this.pinSet = this.vault.hasPin()
        this.vaultReady = true
        await this.expireTrash()
      } catch (_vaultError) {
        this.vaultReady = false
        this.message = '系统加密不可用。只开放普通文字存档，私密与图片功能已关闭。'
      }
    } catch (_error) {
      this.message = '载入本地档案失败。原有数据没有被覆盖，请重试。'
    } finally {
      this.loading = false
      this.refreshDesk()
      this.tryDesk()
    }
  }

  private aiSource: number = 7
  @State aiDiary: string = ''

  private openAIChat(): void {
    if (!this.vaultReady || this.working || this.recordPrivate) { this.flash('请先检查本机密钥状态。'); return }
    this.aiSource = this.view
    this.aiDiary = ''
    if (this.view === 2) {
      const selected = this.selected
      if (!selected) { return }
      const record = this.book.diaries.find((d: Diary): boolean => d.id === selected.id)
      if (!record || !record.body.trim()) { this.flash('只能发送有正文的公开日记。'); return }
      this.aiDiary = record.title + '\n' + record.body
    }
    this.message = ''
    if (this.pinSet && !this.vault.isUnlocked()) {
      this.resumeAction = 'companion'
      this.view = 16
    } else { this.view = 18 }
  }

  private back(): void {
    if (this.working) {
      return
    }
    if (this.view === 1 && this.dirty) {
      this.pendingTab = -1
      this.clearPinInputs()
      this.discard = true
      return
    }
    if (this.changingPin || this.privacyAction) {
      this.clearPinInputs()
      this.message = ''
      this.changingPin = false
      this.privacyAction = false
      this.confirmPublic = false
      if (this.recordPrivate && (!this.vaultOpen || !this.vault.isUnlocked())) {
        this.closeView()
      }
      return
    }
    const v: number = this.view
    if (v === 18 || (v === 16 && this.resumeAction === 'companion')) {
      this.clearPinInputs()
      this.message = ''
      this.resumeAction = ''
      this.aiDiary = ''
      this.view = this.aiSource
      return
    }
    if (v === 16) {
      this.clearPinInputs()
      this.resumeAction = ''
      this.view = 17
      this.message = ''
      return
    }
    if (v === 19) { this.view = this.wardrobeFromProfile ? 0 : 17; this.shelf = 0; return }
    if (v === 20) { this.view = 9; return }
    if (v === 0) {
      this.changeTab(this.tab === 2 ? 3 : 0)
      return
    }
    if (v === 1) {
      this.discardDraft()
      return
    }
    if (v === 2 || v === 13) {
      const source: number = v === 2 ? this.detailSource : (this.searchFromCalendar ? 6 : 0)
      this.closeView()
      this.view = source
      return
    }
    if (v === 3 || v === 6 || v === 12 || v === 15) {
      this.closeView()
      this.tab = 1
      return
    }
    if (v === 4 || v === 7) {
      this.closeView()
      this.tab = 0
      return
    }
    if (v === 5) {
      if (this.profileFromMe) {
        this.closeView()
        this.tab = 3
      } else {
        this.message = ''
        this.view = 8
      }
      return
    }
    if (v === 8) {
      this.booted = false
      this.view = 0
      this.message = ''
      return
    }
    if (v === 9 || v === 10 || v === 11) {
      this.closeView()
      this.tab = 3
      return
    }
    if (v === 14) {
      this.message = ''
      this.view = 4
      return
    }
    this.closeView()
  }

  private clearPinInputs(): void {
    this.currentPin = ''
    this.pinText = ''
    this.pinConfirm = ''
  }

  private closeView(): void {
    this.aiDiary = ''
    this.clearPinInputs()
    this.opened = ''
    this.privacyAction = false
    this.confirmPublic = false
    this.changingPin = false
    this.confirmTool = ''
    this.customMood = ''
    this.resumeAction = ''
    this.draftRevision++
    this.draftLocked = false
    this.pendingTab = -1
    this.generation++
    this.view = 0
    this.badgeOpen = -1
    this.displayedPhoto?.release()
    this.displayedPhoto = undefined
    this.selected = undefined
    this.bodyText = ''
    this.titleText = ''
    this.tagText = ''
    this.attachmentId = ''
    this.pendingPhotos = []
    this.pendingPrivateId = ''
    this.editPrivate = false
    this.recordPrivate = false
    this.dirty = false
    this.discard = false
    this.confirmDelete = false
    this.message = ''
  }

  private openChatDraft(body: string): void {
    if (!body.trim() || body.length > 1200 || this.working || !this.ready) { return }
    if (this.hasDraft) { this.flash('还有未处理的草稿，请先在档案整理中处理。'); return }
    this.closeView()
    this.tab = 1
    this.edit()
    if (this.view !== 1) { return }
    this.bodyText = body
    this.chatDraftNotice = true
    this.changed()
  }

  private async quickSave(): Promise<void> {
    if (!this.quickText.trim() || this.quickText.length > 1200 || this.working || !this.ready) { return }
    // Never replace the only durable draft slot.
    if (this.hasDraft) { this.openShelf(4); this.flash('请先处理原来的草稿；快速记录仍保留。'); return }
    const text: string = this.quickText
    this.edit()
    if (this.view !== 1) { return }
    this.bodyText = text
    this.changed()
    await this.saveDraft()
    if (Number(this.view) === 15) { this.quickText = '' }
  }

  private edit(diary?: Diary): void {
    if (!this.ready || this.working) {
      return
    }
    if (this.hasDraft) {
      this.openShelf(4)
      this.selected = undefined
      this.recordPrivate = false
      this.flash('请先处理上次未完成的草稿。')
      return
    }
    this.editorMore = diary !== undefined
    this.chatDraftNotice = false
    const d: Draft = diary === undefined ? newDraft(new Date()) : diary
    this.editingId = diary === undefined ? '' : diary.id
    this.titleText = d.title
    this.bodyText = d.body
    this.tagText = d.tags
    this.dateText = d.date
    this.timeText = d.time
    this.moodText = d.mood
    this.weatherText = d.weather
    this.favorite = d.favorite
    this.editPrivate = diary !== undefined && this.recordPrivate
    this.attachmentId = d.photoId
    this.pendingPhotos = []
    this.dirty = false
    this.message = ''
    this.view = 1
  }

  private open(d: Diary, locked: boolean = false): void {
    this.detailSource = this.view === 12 || this.view === 13 || this.view === 17 ? this.view : 0
    this.generation++
    this.recordPrivate = locked
    this.selected = d
    this.displayedPhoto?.release()
    this.displayedPhoto = undefined
    if (d.photoId.length > 0) {
      this.photoIndex = 0
      this.zoom = 1
      this.loadPhoto(photos(d.photoId)[0], locked, this.generation)
    }
    this.view = 2
    this.confirmDelete = false
    this.message = ''
  }

  private async saveBook(next: Notebook): Promise<boolean> {
    const active: ArchiveStore | undefined = this.store
    if (!this.ready || this.working || active === undefined) {
      return false
    }
    this.working = true
    this.message = ''
    try {
      const updated = recordProgress(next, this.today)
      await active.write(updated)
      this.book = updated
      this.refreshDesk()
      this.updateRewards()
      if (this.notices) { this.schedule() }
      return true
    } catch (_error) {
      this.message = '操作未保存，请重试。'
      return false
    } finally {
      this.working = false
    }
  }

  private async flipTask(id: string): Promise<void> {
    if (this.working) {
      return
    }
    try {
      await this.saveBook(toggleTask(this.book, id, this.today))
    } catch (_error) {
      this.message = '该任务今天不可操作。'
    }
  }

  private async commitTask(suggestion: string = ''): Promise<void> {
    if (this.working) {
      return
    }
    try {
      const next: Notebook = saveTask(this.book, suggestion ? '' : this.taskId,
        't-' + Date.now().toString(36), suggestion || this.taskLabel,
        suggestion ? true : this.taskRepeat, this.today)
      if (await this.saveBook(next)) {
        this.taskId = ''
        this.taskLabel = ''
        this.taskRepeat = true
        if (this.view === 14) {
          this.view = 4
        }
      }
    } catch (error) {
      this.flash(error instanceof Error ? error.message : '这个任务无法保存。')
    }
  }

  private async commitProfile(): Promise<void> {
    try {
      if (await this.saveBook(saveProfile(this.book, this.nicknameText, this.keeperText))) {
        const fromMe: boolean = this.profileFromMe
        this.closeView()
        this.profileFromMe = false
        this.tab = fromMe ? 3 : 0
      }
    } catch (error) {
      this.flash(error instanceof Error ? error.message : '请检查昵称。')
    }
  }

  private async startWithoutProfile(): Promise<void> {
    if (!this.ready || this.working || this.book.nickname) { return }
    // Local alias only, no account, permissions, network or AI activation.
    this.profileFromMe = false
    this.nicknameText = '记录员'
    this.keeperText = '星璃'
    await this.commitProfile()
  }

  private async pick(): Promise<void> {
    if (!this.vaultReady || this.working || this.picking || photos(this.attachmentId).length >= 4) {
      return
    }
    const revision: number = this.draftRevision
    this.picking = true
    try {
      const chosen: Uint8Array | undefined = await this.vault.pickImage()
      if (chosen !== undefined && this.view === 1 && revision === this.draftRevision) {
        try {
          const id: string = this.opaqueId('tmp-')
          await this.vault.storeImage(id, chosen, false)
          if (revision !== this.draftRevision || this.view !== 1 || this.working) {
            await this.vault.deleteImage(id, false)
            return
          }
          this.pendingPhotos.push(id)
          this.attachmentId = photos(this.attachmentId).concat([id]).join(',')
          this.changed()
          this.flash('已添加图片，可继续选择。')
        } finally {
          chosen.fill(0)
        }
      } else if (chosen !== undefined) {
        chosen.fill(0)
      }
    } catch (_error) {
      this.flash('没有添加图片：请重新选择支持的本地图片。')
    } finally {
      this.picking = false
    }
  }

  private opaqueId(prefix: string): string {
    const bytes: Uint8Array = cryptoFramework.createRandom().generateRandomSync(16).data
    let id: string = prefix
    for (let i: number = 0; i < bytes.length; i++) {
      const value: number = bytes[i]
      id += (value < 16 ? '0' : '') + value.toString(16)
    }
    return id
  }

  private turnPhoto(offset: number): void {
    const d = this.selected
    if (!d || !photos(d.photoId)[this.photoIndex + offset]) { return }
    this.photoIndex += offset
    this.zoom = 1
    this.displayedPhoto?.release()
    this.displayedPhoto = undefined
    this.loadPhoto(photos(d.photoId)[this.photoIndex], this.recordPrivate, ++this.generation)
  }

  private async releasePhotos(list: string, locked: boolean): Promise<void> {
    for (const id of photos(list)) {
      if (!this.backupUnreadable && !this.backupIds.includes(id)) { await this.vault.deleteImage(id, locked) }
    }
  }

  private async loadPhoto(id: string, locked: boolean, revision: number): Promise<void> {
    try {
      const bytes: Uint8Array = await this.vault.readImage(id, locked)
      const content: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer
      const source: image.ImageSource = image.createImageSource(content)
      try {
        const info: image.ImageInfo = await source.getImageInfo()
        const w: number = info.size.width
        const h: number = info.size.height
        if (w < 1 || h < 1 || w > 16000 || h > 16000 || w * h > 32000000) {
          throw new Error('图片尺寸过大。')
        }
        const scale: number = Math.min(1, 1200 / Math.max(w, h))
        const photo: image.PixelMap = await source.createPixelMap({
          desiredSize: { width: Math.max(1, Math.round(w * scale)), height: Math.max(1, Math.round(h * scale)) }
        })
        if (revision === this.generation && this.view === 2 && (!locked || this.vault.isUnlocked())) {
          this.displayedPhoto = photo
        } else {
          await photo.release()
        }
      } finally {
        await source.release()
        bytes.fill(0)
        new Uint8Array(content).fill(0)
      }
    } catch (_error) {
      if (revision === this.generation && this.view === 2) {
        this.flash('图片无法读取，文字内容仍可查看。')
      }
    }
  }

  private async submitPin(): Promise<void> {
    if (!this.vaultReady || this.working) {
      return
    }
    if (!/^\d{6,12}$/.test(this.pinText)) {
      this.message = '请输入 6 到 12 位数字 PIN。'
      return
    }
    this.working = true
    const pin: string = this.pinText
    const verification: string = this.pinConfirm
    this.clearPinInputs()
    try {
      let success: boolean = false
      if (!this.pinSet) {
        if (pin !== verification) {
          this.message = '两次输入的 PIN 不一样。'
          return
        }
        await this.vault.configurePin(pin)
        this.pinSet = this.vault.hasPin()
        success = this.vault.isUnlocked()
      } else {
        success = await this.vault.unlock(pin)
      }
      this.vaultOpen = success
      if (success) {
        this.draftLocked = false
        this.watchSession()
      }
      this.message = success ? '' : 'PIN 不正确，档案仍然锁定。'
      if (success && this.view === 16) {
        const action: string = this.resumeAction
        if (action === 'companion') {
          this.resumeAction = ''
          this.view = 18
        } else {
          this.view = 17
          this.working = false
          await this.tool(action)
        }
      } else if (success && this.privacyAction && this.view === 2) {
        if (this.recordPrivate) {
          this.confirmPublic = true
        } else {
          await this.convertRecord()
        }
      } else if (success && this.pendingPrivateId.length > 0) {
        const id: string = this.pendingPrivateId
        this.pendingPrivateId = ''
        await this.reveal(id)
      } else if (success && this.view === 3) {
        this.closeView()
        this.tab = 1
        this.flash('本次会话已解锁。应用离开前台会锁回。')
      } else if (success && this.view === 11) {
        this.flash('PIN 已保存。')
      }
    } catch (_error) {
      this.message = '未能设置或解锁 PIN，私密档案未打开。'
    } finally {
      this.working = false
    }
  }

  private async savePin(): Promise<void> {
    if (!this.vaultReady || this.working) {
      return
    }
    if (this.pinSet) {
      if (!this.changingPin) {
        return
      }
      if (!/^\d{6,12}$/.test(this.pinText) || this.pinText !== this.pinConfirm || this.currentPin === this.pinText) {
        this.message = '请重复输入相同的新 PIN，需为 6 至 12 位数字并与原 PIN 不同。'
        return
      }
      const current: string = this.currentPin
      const replacement: string = this.pinText
      this.clearPinInputs()
      this.working = true
      try {
        if (await this.vault.changePin(current, replacement)) {
          this.changingPin = false
          this.flash('PIN 已修改，请使用新 PIN 解锁。')
        } else {
          this.message = '原 PIN 不正确。'
        }
      } catch (error) {
        this.message = error instanceof Error ? error.message : '修改失败，请重试。'
      } finally {
        this.vault.lock()
        this.vaultOpen = false
        this.working = false
      }
      return
    }
    await this.submitPin()
  }

  private async convertRecord(): Promise<void> {
    const d: Diary | undefined = this.selected
    const store: ArchiveStore | undefined = this.store
    const fromPrivate: boolean = this.recordPrivate
    if (!d || !store || !this.privacyAction || (fromPrivate && !this.confirmPublic) || !this.vault.isUnlocked()) {
      this.relock()
      return
    }
    this.working = true
    const revision: number = this.generation
    const active = (): boolean => revision === this.generation && this.vault.isUnlocked()
    let staged: string = ''
    let committed: boolean = false
    try {
      for (const source of photos(d.photoId)) {
        const bytes: Uint8Array = await this.vault.readImage(source, fromPrivate)
        try {
          const id: string = this.opaqueId('p-')
          await this.vault.storeImage(id, bytes, !fromPrivate)
          staged = photos(staged).concat([id]).join(',')
        } finally {
          bytes.fill(0)
        }
      }
      const moved: Diary = {
        id: d.id, title: d.title, body: d.body, tags: d.tags, date: d.date, time: d.time,
        mood: d.mood, weather: d.weather, favorite: d.favorite, photoId: staged
      }
      const sealed: string = fromPrivate ? '' : await this.vault.sealText(d.id, JSON.stringify(moved))
      const next: Notebook = movePrivacy(this.book, moved, sealed)
      await store.write(next, active)
      committed = true
      this.book = next
      this.refreshDesk()
      this.updateRewards()
      this.closeView()
      this.tab = 1
      this.flash(fromPrivate ? '已转为公开档案。' : '已单独加锁。')
      if (d.photoId) {
        await this.releasePhotos(d.photoId, fromPrivate)
      }
    } catch (error) {
      if (committed) {
        this.flash('转换已保存，旧加密附件暂未清理。')
      } else {
        if (staged && !(error instanceof Error && error.message.includes('恢复旧值也失败'))) {
          try {
            await this.releasePhotos(staged, !fromPrivate)
          } catch (_cleanup) {
            // An unreferenced encrypted file can remain after the session locks.
          }
        }
        this.confirmPublic = false
        this.message = error instanceof Error ? error.message : '转换失败，请重试。'
      }
    } finally {
      this.working = false
    }
  }

  private async reveal(id: string): Promise<void> {
    if (!this.vaultReady) {
      this.flash('系统加密未就绪，无法打开私密档案。')
      return
    }
    if (!this.vaultOpen) {
      this.pendingPrivateId = id
      this.view = 3
      return
    }
    const entry: PrivateEntry | undefined = this.book.privateEntries.find((item: PrivateEntry): boolean => item.id === id)
    if (!entry) {
      return
    }
    const revision: number = this.generation
    try {
      const plain: string = await this.vault.openText(id, entry.sealed)
      if (revision === this.generation && this.vaultOpen) {
        this.open(decodePrivate(plain, id), true)
      }
    } catch (_error) {
      this.flash('无法解密此档案。原有数据未修改。')
    }
  }

  private async saveDraft(): Promise<void> {
    const activeStore: ArchiveStore | undefined = this.store
    if (activeStore === undefined || !this.ready || this.working || this.picking || (this.editPrivate && !this.vaultOpen)) {
      return
    }
    this.working = true
    this.message = ''
    const locked: boolean = this.editPrivate
    const fresh: boolean = this.editingId.length === 0
    const added: string[] = []
    const was: Diary | undefined = this.editingId.length > 0 ? this.selected : undefined
    const kept: string[] = []
    let committed: boolean = false
    try {
      for (const source of photos(this.attachmentId)) {
        if (!source.startsWith('tmp-')) {
          kept.push(source)
          continue
        }
        const data: Uint8Array = await this.vault.readImage(source, false)
        try {
          const id: string = this.opaqueId('p-')
          await this.vault.storeImage(id, data, locked)
          added.push(id)
          kept.push(id)
        } finally {
          data.fill(0)
        }
      }
      const photoId: string = kept.join(',')
      const draft: Draft = {
        title: this.titleText, body: this.bodyText, tags: this.tagText, mood: this.moodText,
        weather: this.weatherText, date: this.dateText, time: this.timeText, favorite: this.favorite,
        photoId: photoId
      }
      const newId: string = locked ? this.opaqueId('d-') : Date.now().toString() + '-' + (this.book.created + 1).toString()
      let next: Notebook
      if (locked) {
        const id: string = this.editingId || newId
        const single: Notebook = applyDraft(emptyNotebook(), '', id, draft)
        const sealed: string = await this.vault.sealText(id, JSON.stringify(single.diaries[0]))
        next = putPrivate(this.book, id, sealed, this.editingId.length > 0)
      } else {
        next = applyDraft(this.book, this.editingId, newId, draft)
      }
      await activeStore.write(next)
      committed = true
      this.book = next
      this.refreshDesk()
      this.updateRewards()
      this.query = ''
      this.filterDate = ''
      this.filterMood = ''
      this.clearDraft()
      if (fresh && this.bodyText === this.quickText) { this.quickText = '' }
      if (!locked && !MOODS.includes(this.moodText) && !this.moodExtra.includes(this.moodText)) {
        this.moodExtra = this.moodExtra.concat([this.moodText])
        this.remember('moods', JSON.stringify(this.moodExtra))
      }
      this.onlyFavorites = false
      this.tab = 1
      this.closeView()
      if (fresh) {
        this.view = 15
      } else {
        this.message = locked ? '私密档案已加密保存。' : '档案已存到本机。'
      }
      if (was !== undefined && was.photoId.length > 0 && was.photoId !== photoId) {
        try {
          await this.releasePhotos(photos(was.photoId).filter((id: string): boolean => !kept.includes(id)).join(','), locked)
        } catch (_cleanup) {
          this.message = '新版本已保存；旧图片是密文，但暂未能清理。'
        }
      }
    } catch (error) {
      if (added.length && !committed && !(error instanceof Error && error.message.includes('恢复旧值也失败'))) {
        try {
          await this.releasePhotos(added.join(','), locked)
        } catch (_cleanup) {
          // The unattached file remains encrypted.
        }
      }
      if (error instanceof Error) {
        this.message = error.message
      } else {
        const failure: BusinessError = error as BusinessError
        const codeText: string = failure !== undefined && failure.code !== undefined ? failure.code.toString() : ''
        const detail: string = failure !== undefined && failure.message !== undefined && failure.message.length > 0
          ? failure.message : '请重试。'
        this.message = '保存失败（' + codeText + '）：' + detail
      }
    } finally {
      this.working = false
    }
  }

  private async remove(): Promise<void> {
    const activeStore: ArchiveStore | undefined = this.store
    const diary: Diary | undefined = this.selected
    const locked: boolean = this.recordPrivate
    if (activeStore === undefined || diary === undefined || this.working || (locked && !this.vaultOpen)) {
      return
    }
    this.working = true
    try {
      const next: Notebook = recycle(this.book, diary.id, Date.now())
      await activeStore.write(next)
      this.book = next
      this.refreshDesk()
      this.closeView()
      this.tab = 1
      this.flash('已移到回收站，保留 30 天。')
    } catch (_error) {
      this.flash('删除失败，档案仍保留在列表中。')
    } finally {
      this.working = false
    }
  }

  private async toggleFavorite(): Promise<void> {
    const d: Diary | undefined = this.selected
    if (d === undefined || this.working || (this.recordPrivate && !this.vaultOpen)) {
      return
    }
    const draft: Draft = {
      title: d.title, body: d.body, tags: d.tags, mood: d.mood, weather: d.weather,
      date: d.date, time: d.time, favorite: !d.favorite, photoId: d.photoId
    }
    if (this.recordPrivate) {
      const store: ArchiveStore | undefined = this.store
      if (!store || !this.ready) {
        return
      }
      const revision: number = this.generation
      this.working = true
      try {
        const single: Notebook = applyDraft(emptyNotebook(), '', d.id, draft)
        const sealed: string = await this.vault.sealText(d.id, JSON.stringify(single.diaries[0]))
        const next: Notebook = putPrivate(this.book, d.id, sealed, true)
        await store.write(next, (): boolean => revision === this.generation && this.vault.isUnlocked())
        this.book = next
        this.refreshDesk()
        if (revision === this.generation && this.vault.isUnlocked()) {
          this.selected = single.diaries[0]
        }
      } catch (_error) {
        this.flash('操作未保存，请重试。')
      } finally {
        this.working = false
      }
    } else {
      try {
        const next: Notebook = applyDraft(this.book, d.id, d.id, draft)
        if (await this.saveBook(next)) {
          this.selected = next.diaries.find((x: Diary): boolean => x.id === d.id)
        }
      } catch (error) {
        this.flash(error instanceof Error ? error.message : '操作未保存，请重试。')
      }
    }
  }

  private editSelected(): void {
    const d: Diary | undefined = this.selected
    if (d !== undefined) {
      this.edit(d)
    }
  }

  private archiveImage(): Resource {
    if (this.visiblePhase() === 0) {
      return $rawfile('archives-morning.webp')
    }
    if (this.visiblePhase() === 2) {
      return $rawfile('archives-dusk.webp')
    }
    if (this.visiblePhase() === 3) {
      return $rawfile('archives-night.webp')
    }
    return $rawfile('archives-noon.webp')
  }

  private homeHeroHeight(): number {
    // Reference: 369 visible image pixels over 472 content pixels.
    // Never expand to fill whitespace left by an empty or shorter task list.
    return Math.round(this.contentWidth / 1.29)
  }

  private secondaryHeroHeight(): number {
    return Math.max(192, Math.min(235, Math.round(this.contentWidth * 0.53)))
  }

  private changeTab(index: number): void {
    if (index === 4 && this.view === 18 && this.aiSource === 0 && !this.aiDiary) { return }
    if (this.working) {
      return
    }
    if (this.view === 1 && this.dirty) {
      this.pendingTab = index
      this.clearPinInputs()
      this.discard = true
      return
    }
    this.closeView()
    if (index === 4) { this.tab = 0; this.openAIChat(); return }
    this.tab = index
    if (index === 0) {
      this.showPokedFace = false
    }
  }

  private discardDraft(): void {
    this.clearDraft()
    const targetTab: number = this.pendingTab
    const original: Diary | undefined = this.selected
    const locked: boolean = this.recordPrivate
    this.closeView()
    if (targetTab < 0 && original !== undefined && (!locked || (this.vaultOpen && this.vault.isUnlocked()))) {
      this.view = this.detailSource
      this.open(original, locked)
      return
    }
    if (targetTab >= 0) {
      if (targetTab === 4) { this.tab = 0; this.openAIChat(); return }
      this.tab = targetTab
      if (targetTab === 0) {
        this.showPokedFace = false
      }
    }
  }

  private taskIcon(label: string): string {
    if (label.indexOf('水') >= 0) {
      return 'water'
    }
    if (label.indexOf('走') >= 0 || label.indexOf('散步') >= 0 || label.indexOf('运动') >= 0) {
      return 'walk'
    }
    return 'books'
  }

  private doneToday(): number {
    return tasksForDay(this.book, this.today).filter((t: DailyTask): boolean => t.doneOn === this.today).length
  }

  private moodCount(word: string): number {
    return this.book.diaries.filter((d: Diary): boolean => d.mood === word).length
  }

  private publicEntries(): Diary[] {
    return visibleEntries(this.book, '', false)
  }

  private favoriteEntries(): Diary[] {
    return visibleEntries(this.book, '', true)
  }

  private searchEntries(): Diary[] {
    const d: string = this.filterDate
    const m: string = this.filterMood
    const q: string = this.query.trim().toLowerCase()
    return visibleEntries(this.book, '', false).filter((e: Diary): boolean => {
      if (m.length > 0 && e.mood !== m) {
        return false
      }
      if (d.length > 0 && e.date !== d) {
        return false
      }
      if (q.length === 0) {
        return true
      }
      return (e.title + ' ' + e.body + ' ' + e.tags).toLowerCase().indexOf(q) >= 0
    })
  }

  private selTags(): string[] {
    if (this.selected === undefined) {
      return []
    }
    return this.selected.tags.split(/[,，]/).filter((x: string): boolean => x.trim().length > 0)
  }

  private selFavorite(): boolean {
    return this.selected !== undefined && this.selected.favorite
  }

  private moodOptions(): SelectOption[] {
    const list: SelectOption[] = []
    const all: string[] = this.moods()
    for (let i: number = 0; i < all.length; i++) {
      list.push({ value: all[i] })
    }
    return list
  }

  private weatherOptions(): SelectOption[] {
    const list: SelectOption[] = []
    for (let i: number = 0; i < WEATHER.length; i++) {
      list.push({ value: WEATHER[i] })
    }
    return list
  }

  private filterMoodOptions(): SelectOption[] {
    const list: SelectOption[] = [{ value: '全部' }]
    const all: string[] = this.moods()
    for (let i: number = 0; i < all.length; i++) {
      list.push({ value: all[i] })
    }
    return list
  }

  private filterMoodIndex(): number {
    const i: number = this.moods().indexOf(this.filterMood)
    return i < 0 ? 0 : i + 1
  }

  private badgeList(): BadgeInfo[] {
    const list: BadgeInfo[] = [
      { label: '初次存档', rule: '保存第一篇日记', met: this.book.created > 0 },
      { label: '三日不鸽', rule: '公开档案连续记录三天', met: publicStreak3(this.book) },
      { label: '生活观察家', rule: '累计保存十篇档案', met: this.book.created >= 10 },
      {
        label: '快乐收藏家', rule: '五篇开心的公开档案',
        met: this.book.diaries.filter((d: Diary): boolean => d.mood === '开心').length >= 5
      },
      { label: '时间收藏家', rule: '用公开档案记录三十个日期', met: publicDays(this.book) >= 30 },
      {
        label: '夜猫子', rule: '深夜保存一篇公开档案',
        met: this.book.diaries.some((d: Diary): boolean => d.time < '06:00' || d.time >= '22:00')
      },
      { label: '不许再戳了', rule: '累计点击角色五十次', met: this.pokeCount >= 50 },
      { label: '平凡的奇迹', rule: '累计保存一百篇档案', met: this.book.created >= 100 }
    ]
    return list
  }

  private badge(): BadgeInfo {
    const list: BadgeInfo[] = this.badgeList()
    const index: number = this.badgeOpen >= 0 && this.badgeOpen < list.length ? this.badgeOpen : 0
    return list[index]
  }

  private badgeCount(): number {
    return this.badgeList().filter((b: BadgeInfo): boolean => b.met).length
  }

  private async updateRewards(): Promise<void> {
    const prefs: preferences.Preferences | undefined = this.achievementPrefs
    if (!this.booted || !this.ready || !this.book.nickname || !prefs) {
      return
    }
    const next: RewardHistory = grantRewards(this.rewards, this.today,
      this.badgeList().map((badge: BadgeInfo): boolean => badge.met))
    if (next.visits.length === this.rewards.visits.length && next.badges.length === this.rewards.badges.length) {
      return
    }
    try {
      prefs.putSync('rewards.v1', JSON.stringify(next))
      this.rewards = next
      await prefs.flush()
    } catch (_error) {
      this.flash('经验奖励未能写入本机，请稍后重试。')
    }
  }

  private xp(): number {
    return this.book.created * 20 + this.book.taskXp + rewardXp(this.rewards)
  }

  private level(): number {
    return Math.floor(this.xp() / 100) + 1
  }

  private levelTitle(): string {
    const l: number = this.level()
    return l < 5 ? '初来乍到' : l < 10 ? '见习记录员' : '时光收藏家'
  }

  @Builder
  Face(name: string, size: number, round: boolean) {
    Stack() {
      Image($rawfile('expressions.webp'))
        .width(size * 4).height(size * 3).objectFit(ImageFit.Fill)
        .position({
          x: -(this.faces.indexOf(name) % 4) * size,
          y: -Math.floor(this.faces.indexOf(name) / 4) * size
        })
    }
    .width(size).height(size)
    .borderRadius(round ? size / 2 : 11)
    .border({ width: 2, color: round ? '#c29b61' : '#fce6c2' })
    .clip(true)
  }

  private pageTitle(): string {
    if (this.view === 0) {
      if (this.tab === 1) { return '时光手账' }
      if (this.tab === 2) { return this.badgeOpen >= 0 ? '成就详情' : '成就收藏册' }
      return '我的档案'
    }
    if (this.view === 1) { return this.editingId ? '编辑档案' : '新建档案' }
    if (this.view === 5) { return this.profileFromMe ? '编辑资料' : '写在扉页' }
    if (this.view === 14) { return this.taskId ? '编辑任务' : '新建任务' }
    if (this.view === 17) { return ['档案馆小屋','时光信箱','专注时钟','生活周报','档案整理','手账偏好'][this.shelf] }
    if (this.view === 19) { return '星璃衣橱 / 时节' }
    if (this.view === 20) { return '桌面服务卡片' }
    return ['', '', '档案详情', '私密存档', '每日任务', '', '存档日历', '聊几句', '第一次见面',
      '应用设置', '心情统计', '隐私设置', '重要回忆', '搜索与筛选', '', '存档回执', '验证身份'][this.view] || '今日已存档'
  }

  @Builder
  Head(title: string, back: boolean) {
    Row({ space: 8 }) {
      if (back) {
        Button('‹').fontSize(28).fontColor(this.ink).backgroundColor(Color.Transparent).width(36).height(42)
          .padding(0).enabled(!this.working).accessibilityText('返回')
          .onClick(() => {
            if (this.view === 0 && this.badgeOpen >= 0) { this.badgeOpen = -1 }
            else { this.back() }
          })
      }
      Text(title).fontSize(23).fontFamily(this.serif).fontWeight(FontWeight.Bold).fontColor(this.ink)
        .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').height(62).padding({ left: 14, right: 14 }).backgroundColor('#f3e6ce')
      .border({ width: { bottom: 1 }, color: '#d6c39d' })
  }

  @Builder
  Box(title: string, body: string) {
    Column({ space: 5 }) {
      Text(title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
      if (body.length > 0) {
        Text(body).fontSize(14).lineHeight(21).fontColor('#513824').width('100%')
      }
    }.width('100%').padding(13).margin({ top: 10 }).backgroundColor('#fff9eb')
      .border({ width: 1, color: '#d6c39d' }).borderRadius(11).alignItems(HorizontalAlign.Start)
  }

  @Builder
  Splash() {
    Column() {
      Text('✦ 时光档案馆').fontSize(10).letterSpacing(2).fontWeight(FontWeight.Bold).fontColor('#77573a').width('100%').textAlign(TextAlign.Center)
      Text('今日已存档').fontSize(40).lineHeight(46).fontFamily(this.serif).fontWeight(FontWeight.Bold).letterSpacing(2.4).fontColor('#573922').width('100%').textAlign(TextAlign.Center).margin({ top: 7, bottom: 12 })
      Column({ space: 6 }) {
        Image($rawfile('archives-noon.webp')).width('100%').aspectRatio(1.5).objectFit(ImageFit.Cover)
          .borderRadius(13).border({ width: 1, color: '#caab79' }).margin({ bottom: 9 })
        Text('每个普通的今天，都值得被保存。').fontSize(16).lineHeight(25).fontColor(this.ink).textAlign(TextAlign.Center)
        Text('时光档案馆 · 本地离线手账').fontSize(16).lineHeight(25).fontColor(this.muted).textAlign(TextAlign.Center)
        Button('翻开档案簿').fontSize(15).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(10).width('100%')
          .height(46).padding({ left: 12, right: 12 }).margin({ top: 11 })
          .enabled(this.ready)
          .onClick((): void => {
            this.booted = true
            this.updateRewards()
            this.tab = 0
            this.view = this.book.nickname.length === 0 ? 8 : 0
          })
        if (!this.ready) {
          Text(this.message.length > 0 ? this.message :
            (this.loading ? '正在载入本地档案…' : '本地档案尚未载入。'))
            .fontSize(13).lineHeight(20).textAlign(TextAlign.Center)
            .fontColor(this.message.length > 0 ? '#7a352f' : this.muted)
          if (!this.loading) {
            Button('重试载入').fbtn().height(38).onClick((): void => { this.load() })
          }
        }
      }.width('100%').padding({ left: 6, right: 6, top: 6, bottom: 10 })
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding({ left: 16, right: 16 }).backgroundColor(this.paper)
  }

  @Builder
  NavItem(label: string, icon: string, index: number) {
    Column({ space: 1 }) {
      Image($rawfile('icons/' + icon + '.png')).width(27).height(27).objectFit(ImageFit.Contain).blendMode(BlendMode.MULTIPLY)
      Text(label).fontSize(12).fontFamily(this.serif).fontColor((this.view === 18 && index === 4 || this.view !== 18 && this.tab === index) ? '#435236' : '#67482d')
    }.layoutWeight(1).height(51).justifyContent(FlexAlign.Center).padding({ top: 4, bottom: 3 })
      .backgroundColor((this.view === 18 && index === 4 || this.view !== 18 && this.tab === index) ? '#edddb9' : Color.Transparent)
      .borderRadius(7)
      .border({ width: { bottom: (this.view === 18 && index === 4 || this.view !== 18 && this.tab === index) ? 3 : 0 }, color: '#788957' })
      .onClick((): void => {
        this.changeTab(index)
      })
  }

  private seasonTone(): number {
    const name = this.seasonName()
    if (name === '流萤') { return 0.78 }
    if (name === '中秋') { return 0.88 }
    if (name === '初雪' || name === '樱花') { return 1.06 }
    return 1
  }

  private seasonSaturation(): number {
    const name = this.seasonName()
    return name === '初雪' ? 0.67 : name === '枫叶' || name === '圣诞' || name === '新春' ? 1.17 : 1
  }

  private seasonWash(): string {
    const name = this.seasonName()
    if (name === '初雪') { return '#55C7E3F7' }
    if (name === '樱花') { return '#23FFD5DC' }
    if (name === '枫叶') { return '#28E9A867' }
    if (name === '流萤') { return '#22718C55' }
    if (name === '中秋') { return '#227F7AAB' }
    return '#00000000'
  }

  @Builder
  SceneDecoration(heroHeight: number) {
    if (this.seasonName() !== '') {
      Row().width('100%').height(heroHeight).backgroundColor(this.seasonWash()).hitTestBehavior(HitTestMode.None)
      Image($rawfile('seasons/' + this.seasonName() + '.svg')).width('100%').height(heroHeight)
        .objectFit(ImageFit.Fill).scale({ x: this.seasonName() === '中秋' ? 1.35 : 1.15, y: 1.13, centerX: '15%', centerY: '0%' })
        .translate({ x: this.seasonName() === '新春' ? 30 : 0 }).hitTestBehavior(HitTestMode.None)
      if (['樱花','流萤','枫叶','初雪','新春'].includes(this.seasonName())) {
        Image($rawfile('seasons/' + this.seasonName() + '.svg')).width('100%').height(heroHeight)
          .objectFit(ImageFit.Fill).scale({ x: -1.06, y: 1.02, centerX: '50%', centerY: '0%' })
          .translate({ x: this.seasonName() === '新春' ? -30 : -8, y: this.seasonName() === '初雪' ? 14 : 0 })
          .opacity(0.88).hitTestBehavior(HitTestMode.None)
      }
      if (this.seasonName() === '初雪') {
        Image($rawfile('seasons/初雪.svg')).width('86%').height(heroHeight * 0.8)
          .position({ left: '2%', top: '15%' }).objectFit(ImageFit.Fill).opacity(0.70).hitTestBehavior(HitTestMode.None)
      }
      Text(this.seasonName()).fontSize(12).fontColor(this.ink).backgroundColor('#E8FFF9EB')
        .border({ width: 1, color: '#c8b48d' }).borderRadius(9).padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .position({ left: 9, top: 8 }).hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  Hero(heroHeight: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.archiveImage()).width('100%').height(heroHeight).objectFit(ImageFit.Cover).alt($rawfile('archives-noon.webp'))
        .brightness(this.seasonTone()).saturate(this.seasonSaturation()).hitTestBehavior(HitTestMode.None)
      this.SceneDecoration(heroHeight)
      Text(this.flags[this.visiblePhase()] + '档案馆').fontSize(11).fontColor('#fff9ea').backgroundColor('#B84C3728')
        .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(16).position({ top: 9, right: 8 })
      if (this.view === 0) {
        if (this.decor >= 0 && this.book.created >= this.marks[this.decor]) {
          Image($rawfile('decor/item' + this.decor + '.svg')).width(55).height(50).position({ bottom: 7, left: '33%' })
            .onClick(() => { this.flash('收藏：' + this.decorNames[this.decor]) })
        }
        Column() {}.width('22%').height('21%').position({ left: '21%', top: '40%' }).accessibilityText('窗边的猫')
          .onClick(() => { this.flash('喵！窗台巡逻员正在打盹。') })
        Column() {}.width('26%').height('18%').position({ left: '8%', top: '3%' }).accessibilityText('看看窗外')
          .onClick(() => { this.flash(['晨光刚爬上窗沿。','阳光把书页晒得暖暖的。','晚霞像一枚橘色邮票。','窗外还有一颗星星没睡。'][this.visiblePhase()]) })
        Column() {}.width('15%').height('16%').position({ left: '68%', top: '74%' }).accessibilityText('桌上的杯子')
          .onClick(() => { this.flash('今天喝的是桂花茶，你也来一杯？') })
        Column() {}.width('29%').height('41%').position({ right: '8%', top: '20%' }).accessibilityText('长按星璃')
          .gesture(LongPressGesture().onAction(() => { this.flash('嘘，书架后面藏着我的第一封信。') }))

      }
      Button('戳一戳').fontSize(13).fontColor(this.ink).backgroundColor('#fcf0db')
        .border({ width: 1, color: '#ae8a5b' }).borderRadius(20).height(34)
        .padding({ left: 10, right: 10 }).position({ bottom: 9, right: 10 }).onClick(() => { this.poke() })
      if (this.homeFace() !== '正常') {
        Column({ space: 3 }) {
          this.Face(this.homeFace(), 70, false)
          Text(this.book.keeper + ' · ' + this.homeFace()).fontSize(11).fontColor('#5e4026').backgroundColor('#fff0d7')
            .border({ width: 1, color: '#bc9b68' }).borderRadius(14).padding({ left: 7, right: 7, top: 2, bottom: 2 })
        }.position({ bottom: 50, right: 10 }).hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').height(heroHeight).clip(true).backgroundColor('#cda57a')
  }

  @Builder
  Mast() {
    Row() {
      Image($rawfile('replica/title-ink.png')).width(202).height(39).objectFit(ImageFit.Contain).accessibilityText('今日已存档')
      Blank()
      Button() { Image($rawfile('icons/gear.png')).width(27).height(27).objectFit(ImageFit.Contain) }
        .width(38).height(42).backgroundColor(Color.Transparent).padding(2)
        .accessibilityText('设置').onClick(() => { this.view = 9; this.message = '' })
    }.width('100%').height(62).padding({ left: 14, right: 14 }).backgroundColor('#f3e6ce')
      .border({ width: { bottom: 1 }, color: '#d6c39d' })
  }

  @Builder
  HomeXP() {
    Row({ space: 8 }) {
      Text('Lv.' + this.level()).fontSize(12).fontColor(this.ink).backgroundColor('#fff9eb').borderRadius(20)
        .padding({ left: 9, right: 9, top: 3, bottom: 3 }).border({ width: 1, color: '#d6c39d' })
      Progress({ value: this.xp() % 100, total: 100 }).color('#768b59').backgroundColor('#e5d7bb').layoutWeight(1).height(7)
      Text((this.xp() % 100).toString() + ' / 100 XP').fontSize(12).fontColor(this.muted)
    }.width('100%').height(42).padding({ left: 12, right: 12 }).backgroundColor('#f3e6ce')
  }

  @Builder
  Portrait(index: number, size: number) {
    Stack() {
      Image($rawfile('wardrobe.png')).width(size * 3).height(size * 2).objectFit(ImageFit.Fill)
        .position({ x: -(index % 3) * size, y: -Math.floor(index / 3) * size })
    }.width(size).height(size).clip(true).borderRadius(size / 2).border({ width: 1, color: '#bc9049' })
  }

  @Builder
  ChosenPortrait(size: number) {
    ForEach([this.outfit], (n: number) => {
      this.Portrait(n, size)
    }, (n: number) => n.toString())
  }

  @Builder
  ShelfTitle(title: string) {
    Text(title).fontFamily(this.serif).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.ink)
      .width('100%').margin({ top: 14, bottom: 7 })
  }

  @Builder
  Companion() {
    Row({ space: 10 }) {
      this.ChosenPortrait(76)
      Column({ space: 6 }) {
        Text(this.book.keeper + ' · ' + ['陌生访客','熟悉的人','档案馆伙伴','重要朋友','时光见证者'][this.tier()])
          .fontFamily(this.serif).fontSize(17).fontColor(this.ink)
        Text('好感 ' + this.bonds() + '   /   ' + [100,300,600,1000,'已满阶'][this.tier()]).fontSize(12).fontColor(this.muted)
        Progress({ value: Math.min(1000,this.bonds()), total: [100,300,600,1000,1000][this.tier()] })
          .color('#9b603b').backgroundColor('#ebd5b4').width('100%')
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').margin({ top: 14 })
    ForEach([this.sceneText + this.greeting()], (key: string) => {
      this.Box(this.book.keeper + '的便签', this.sceneText || this.greeting())
    }, (key: string) => key)
    Flex({ wrap: FlexWrap.Wrap }) {
      Button('拍拍肩').fbtn().margin(3).onClick(() => { this.sceneText = '嗯？要我陪你坐一会儿吗？' })
      Button('摸摸头').fbtn().margin(3).onClick(() => { this.view = 7; this.dialogueIndex = 3 })
      Button(this.dailyGift === this.today ? '今日已送花' : '送一朵花').fbtn().margin(3)
        .enabled(this.dailyGift !== this.today).onClick(() => {
          this.dailyGift = this.today
          this.giftPoints += 5
          this.remember('gift', this.today)
          this.remember('giftPoints', this.giftPoints)
          this.sceneText = '谢谢！我把它夹进今天的书页里。好感 +5'
        })
    }
    if (this.tier() >= 2) {
      this.Box('星璃的旧书签', this.tier() >= 3 ? '我刚来这里的时候，书架上空空的。你写下的每一天，都是这间小屋的灯。' :
        '第一张书签是窗台那只猫叼来的。上面只写了两个字，明天。')
    }
    Button('离线对话').fbtn().width('100%').onClick(() => { this.view = 7; this.dialogueIndex = 0 })
    Button('与星璃自由聊天 · AI').fbtn().width('100%').backgroundColor(this.green).fontColor('#fff9eb')
      .margin({ top: 14 }).onClick(() => { this.openAIChat() })
    Button('星璃衣橱 / 时节').fbtn().width('100%').margin({ top: 10 }).onClick(() => { this.wardrobeFromProfile = false; this.view = 19 })
    this.ShelfTitle('生日 · 月-日')
    Row({ space: 8 }) {
      TextInput({ text: this.birthInput, placeholder: 'MM-DD（5 位，可清除）' }).maxLength(5).fInput().layoutWeight(1)
        .onChange((v: string) => { this.birthInput = v })
      Button('记住').fbtn().onClick(() => {
        if (this.birthInput && !checkedDate('2000-' + this.birthInput)) { this.flash('请检查日期。'); return }
        this.birthday = this.birthInput
        this.remember('birthday', this.birthday)
        this.flash('生日设置已保存。')
      })
    }
  }

  @Builder
  Wardrobe() {
    Column() {
    this.ShelfTitle('星璃的衣橱')
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
      ForEach(this.outfits, (label: string, n: number) => {
        Column({ space: 5 }) {
          this.Portrait(n, 68)
          Text(label).fontFamily(this.serif).fontColor(this.ink).fontSize(14)
          Text(this.outfit === n ? '穿戴中' : (this.bonds() >= this.costs[n] ? '换上' : '好感 ' + this.costs[n]))
            .fontColor(this.green).fontSize(12)
        }.width('31.5%').padding(10).borderRadius(10).margin({ bottom: 8 })
          .border({ width: this.outfit === n ? 2 : 1, color: this.outfit === n ? this.green : '#d6c39d' })
          .backgroundColor(this.outfit === n ? '#e5e8d2' : '#fff9eb')
          .onClick(() => {
            if (this.bonds() < this.costs[n]) { this.flash('多来看看我，再解锁这套衣服吧。'); return }
            this.outfit = n
            this.remember('outfit', n)
          })
      }, (name: string) => name)
    }
    this.ShelfTitle('档案馆时节')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach([0,1,2,3,4,5,7,8,6], (n: number) => {
        Button(['随月份','无','樱花','流萤','枫叶','初雪','新春','中秋','圣诞'][n]).fbtn()
          .backgroundColor(this.season === n ? '#e5e8d2' : '#fff9eb').borderRadius(18).margin(3)
          .onClick(() => { this.selectSeason(n) })
      })
    }

    Text(this.seasonName() === '' ? '原始小屋' : '当前时节 · ' + this.seasonName())
      .fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.green).width('100%').margin({ top: 8, bottom: 8 })
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.archiveImage()).width('100%').aspectRatio(1.5).objectFit(ImageFit.Contain)
        .brightness(this.seasonTone()).saturate(this.seasonSaturation())
      this.SceneDecoration(Math.round(Math.max(1, this.contentWidth - 32) / 1.5))
    }.width('100%').aspectRatio(1.5).clip(true).borderRadius(11)
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach([-1,0,1,2,3], (phase: number) => {
        Button(phase < 0 ? '随时间' : ['清晨','午后','黄昏','夜晚'][phase]).fbtn().borderRadius(18)
          .backgroundColor(this.chosenPhase === phase ? '#e5e8d2' : '#fff9eb').margin(3)
          .onClick(() => { this.selectScenePhase(phase) })
      })
    }.width('100%').margin({ top: 8 })
    Text('时节和时段将同步到小屋。选择随时间可恢复自动切换。')
      .fontSize(12).fontColor(this.muted).width('100%')
    this.ShelfTitle('小屋收藏')
    Text('随存档数点亮 · ' + this.book.created + ' 篇').fontSize(13).fontColor(this.muted).width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.decorNames, (name: string, n: number) => {
        Button(name + (this.book.created >= this.marks[n] ? (this.decor === n ? ' ✓' : '') : ' · ' + this.marks[n] + ' 篇'))
          .fbtn().margin(3).enabled(this.book.created >= this.marks[n]).onClick(() => {
            this.decor = this.decor === n ? -1 : n
            this.remember('decor', this.decor)
          })
      })
    }
    }.width('100%')
  }

  @Builder
  Mailbox() {
    Column({ space: 5 }) {
    this.ShelfTitle('写给未来的自己')
    Text('普通信件，按本机日期拆封。请勿填写敏感内容。').fontSize(12).fontColor(this.muted).width('100%')
    TextArea({ text: this.note, placeholder: '等你读到这里的时候……（最多 1200 字）' }).fArea().height(144).maxLength(1200)
      .margin({ top: 10 }).onChange((v: string) => { this.note = v })
    this.CharCount(this.note, 1200)
    Row({ space: 5 }) {
      TextInput({ text: this.due, placeholder: 'YYYY-MM-DD（10 位）' }).fInput().layoutWeight(1).maxLength(10)
        .onChange((v: string) => { this.due = v })
      Button('明天').fbtn().onClick(() => { this.due = shiftDay(this.today,1) })
      Button('30 天后').fbtn().onClick(() => { this.due = shiftDay(this.today,30) })
    }.margin({ top: 10 })
    Button('盖上火漆 · 封存').fbtn().backgroundColor('#934832').fontColor('#fff4da').width('100%')
      .enabled(!this.working).margin({ top: 12 }).onClick(() => { this.sendLetter() })
    }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
    this.ShelfTitle('寄存的信 · ' + this.book.letters.length)
    ForEach(this.book.letters, (letter: Letter) => {
      Column({ space: 8 }) {
        Row() {
          Text('✉   ' + letter.due).fontColor(this.ink).layoutWeight(1)
          Button(letter.due > this.today ? '未到期' : (this.opened === letter.id ? '收起' : '拆信')).fbtn()
            .enabled(letter.due <= this.today).onClick(() => { this.opened = this.opened === letter.id ? '' : letter.id })
          Button(this.confirmTool === letter.id ? '确认删除' : '删除').fbtn().margin({ left: 4 }).onClick(() => {
            if (this.confirmTool === letter.id) { this.removeLetter(letter.id) } else { this.confirmTool = letter.id }
          })
        }
        if (this.opened === letter.id && letter.due <= this.today) {
          Text(letter.text).fontFamily(this.serif).fontSize(this.readingSize).lineHeight(this.readingSize+10)
            .fontColor(this.ink).width('100%')
        }
      }.padding(10).borderRadius(8).backgroundColor('#fff5df').margin({ bottom: 7 })
    }, (letter: Letter) => letter.id)
  }

  @Builder
  Study() {
    this.ShelfTitle('陪你读一会儿')
    Column({ space: 12 }) {
      this.ChosenPortrait(88)
      Text(this.focus.end ? (this.focus.rest ? '休息中' : '专注中') : '累计专注 ' + this.focus.total + ' 分钟')
        .fontColor(this.muted).fontSize(14)
      Text(this.focus.end ? Math.floor(this.seconds / 60).toString().padStart(2,'0') + ':' +
        (this.seconds % 60).toString().padStart(2,'0') : (this.focusInput || '00') + ':00')
        .fontColor(this.green).fontSize(50).fontWeight(FontWeight.Medium)
      if (this.focus.end) {
        Progress({ value: this.focus.minutes * 60 - this.seconds, total: this.focus.minutes * 60 }).color(this.green)
        Button('提前结束').fbtn().onClick(() => { this.finishFocus(false) })
      } else {
        TextInput({ text: this.focusInput, placeholder: '1–120 分钟' }).type(InputType.Number).fInput().maxLength(3)
          .onChange((s: string) => { this.focusInput = s })
        this.CharCount(this.focusInput, 3)
        Row({ space: 10 }) {
          Button('开始专注').fbtn().backgroundColor(this.green).fontColor('#fff8e9').onClick(() => { this.startFocus(false) })
          Button('休息 5 分钟').fbtn().onClick(() => { this.startFocus(true) })
        }
      }
    }.padding(16).width('100%').backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
    this.ShelfTitle('关联任务')
    Text('到时自动完成选中的当日任务。退到后台后，返回时结算。').fontSize(12).fontColor(this.muted).width('100%')
    ForEach(tasksForDay(this.book, this.today), (task: DailyTask) => {
      Button((this.chosenTask === task.id ? '✓  ' : '') + task.label).fbtn().margin({ top: 6 })
        .enabled(!this.focus.end && task.doneOn !== this.today)
        .onClick(() => { this.chosenTask = this.chosenTask === task.id ? '' : task.id })
    }, (task: DailyTask) => task.id + task.label + task.doneOn)
  }
  @Builder
  ReviewDays() {
    this.ShelfTitle('这一周')
    Row({ space: 10 }) {
      this.StatTile(this.book.diaries.filter((d: Diary) => d.date >= shiftDay(this.today,-6) && d.date <= this.today).length.toString(), '最近 7 天记下的回忆')
      this.StatTile(this.doneToday() + '/' + tasksForDay(this.book,this.today).length, '今日任务')
    }.width('100%')
    Row({ space: 10 }) {
      this.StatTile(this.book.diaries.reduce((total: number,d: Diary) => total + d.body.length,0).toString(), '累计记录字数')
      this.StatTile(streak(this.book,this.today).toString(), '连续记录天数')
    }.width('100%').margin({ top: 10 })
    this.Box('公开手账', this.weeklySummary())
    Row() {
      ForEach([6,5,4,3,2,1,0], (n: number) => {
        Column({ space: 5 }) {
          Text(shiftDay(this.today,-n).slice(-2)).fontSize(11).fontColor(this.muted)
          Text((this.dayMood(shiftDay(this.today,-n)) || '·').slice(0,2)).fontSize(12).fontColor(this.ink)
        }.width('13.5%').height(62).justifyContent(FlexAlign.Center).borderRadius(9)
          .backgroundColor(this.moodColor(shiftDay(this.today,-n)))
      })
    }.width('100%').justifyContent(FlexAlign.SpaceBetween).margin({ top: 12 })
    Row({ space: 6 }) {
      Button('心情月历').fbtn().onClick(() => { this.calendarMonth = this.today.slice(0,7); this.view = 6 })
      Button('心情统计').fbtn().onClick(() => { this.view = 10 })
    }.margin({ top: 10 })
    this.ShelfTitle('往日回忆')
    if (this.memories().length > 0) {
      ForEach([this.memoryIndex.toString()], (key: string) => {
        this.RecordCard(this.memories()[this.memoryIndex % this.memories().length])
      }, (key: string) => key)
      Row({ space: 6 }) {
        Button('换一篇').fbtn().onClick(() => { this.memoryIndex += 1 + Math.floor(Math.random() * (this.memories().length - 1)) })
        Button('最早一篇').fbtn().onClick(() => { this.memoryIndex = this.memories().length - 1 })
        Button('往年今天').fbtn().onClick(() => {
          const i = this.memories().findIndex((d: Diary): boolean => d.date.slice(5) === this.today.slice(5))
          if (i < 0) { this.flash('往年的今天还没有公开档案。') } else { this.memoryIndex = i }
        })
      }.margin({ top: 10 })
    } else {
      this.Box('留给明天', '保存公开日记后，从明天起就能在这里重读。')
    }
  }

  @Builder
  Organize() {
    this.ShelfTitle('草稿箱')
    if (this.hasDraft) {
      Row({ space: 8 }) {
        Button('接着写').fbtn().onClick(() => { this.tool('resume') })
        Button(this.confirmTool === 'drop' ? '确认丢弃' : '丢弃草稿').fbtn().onClick(() => {
          if (this.confirmTool === 'drop') { this.tool('drop') } else { this.confirmTool = 'drop' }
        })
      }
    } else {
      Text('没有未完成的草稿。').fontColor(this.muted).fontSize(13).width('100%')
    }
    this.ShelfTitle('回收站 · ' + this.book.bin.length)
    Text('保留 30 天。过期后不可恢复。历史备份不随删除清空。').fontSize(12).fontColor(this.muted).width('100%')
    ForEach(this.book.bin, (item: BinItem) => {
      Column({ space: 6 }) {
        Text(item.locked ? '私密档案 · 内容已隐藏' : decodePrivate(item.data,item.id).title)
          .fontColor(this.ink).fontSize(16).width('100%').maxLines(2)
        Text(localDate(new Date(item.expires)) + ' 到期').fontColor(this.muted).fontSize(12).width('100%')
        Row({ space: 8 }) {
          Button('恢复').fbtn().enabled(item.expires > Date.now()).onClick(() => { this.tool('+' + item.id) })
          Button(this.confirmTool === item.id ? '确认永久删除' : '永久删除').fbtn().fontColor('#843827')
            .onClick(() => {
              if (this.confirmTool === item.id) { this.tool('-' + item.id) } else { this.confirmTool = item.id }
            })
        }
      }.width('100%').padding(12).margin({ top: 9 }).backgroundColor('#fff3da').borderRadius(10)
    }, (b: BinItem) => b.id)
    this.ShelfTitle('带走你的记录')
    this.Box('导出公开记录', '将全部公开日记导出为可阅读的 Markdown 文字文件。不会包含私密档案、图片、聊天、草稿或回收站；文件未加密，不用于恢复应用。')
    Button('导出全部公开文字 · ' + this.book.diaries.length.toString() + ' 篇').fbtn()
      .enabled(this.ready && !this.working && this.book.diaries.length > 0).margin({ top: 8 })
      .onClick(() => { this.confirmTool = 'exportAll' })
    if (this.confirmTool === 'exportAll') {
      Text('导出后，能打开这个文件的人可以阅读内容。请仅保存到可信位置。').fontSize(13)
        .fontColor('#852e28').width('100%').margin({ top: 8 })
      Row({ space: 8 }) {
        Button('取消').fbtn().onClick(() => { this.confirmTool = '' })
        Button('选择文件位置').fbtn().enabled(!this.working).onClick(() => { this.exportAllPublic() })
      }.margin({ top: 8 })
    }
    this.ShelfTitle('本机备份')
    ForEach([this.backupTime], (key: string) => {
      this.Box(this.backupTime || '尚无快照', '保存一份本机加密快照，含当前档案、附件引用、资料、信件和任务。无法跨设备或卸载恢复。草稿、回收站和偏好不在快照内。')
    }, (key: string) => key)
    Row({ space: 6 }) {
      Button(this.backupTime ? '更新备份' : '创建备份').fbtn().enabled(!!this.backupStore && !this.working).onClick(() => { this.confirmTool = 'backup' })
      Button('恢复备份').fbtn().enabled(!!this.backupStore && !!this.backupTime && !this.hasDraft && !this.working).onClick(() => { this.confirmTool = 'restore' })
    }.margin({ top: 10 })
    Button('清除本机快照').fbtn().fontColor('#843827')
      .enabled(!!this.backupStore && !!this.backupTime && !this.working)
      .onClick(() => { this.confirmTool = 'clearBackup' }).margin({ top: 8 })
    if (this.confirmTool === 'restore' || this.confirmTool === 'backup' || this.confirmTool === 'clearBackup') {
      Text(this.confirmTool === 'restore' ? '将替换当前档案、资料、任务和信件，并清空回收站。备份时公开的内容会恢复为公开。' :
        this.confirmTool === 'clearBackup' ? '将清除这份本机快照，不能再用它恢复。当前档案保持不变。' :
        '将覆盖原有快照。请确认当前档案是需要保留的版本。').fontSize(13).fontColor('#852e28').margin({ top: 12 })
      Row({ space: 8 }) {
        Button('取消').fbtn().onClick(() => { this.confirmTool = '' })
        Button('确认执行').fbtn().enabled(!this.working).onClick(() => { this.tool(this.confirmTool) })
      }.margin({ top: 8 })
    }
  }

  @Builder
  OptionsPage() {
    Column({ space: 6 }) {
    this.ShelfTitle('阅读字号')
    Row({ space: 8 }) {
      ForEach([14,16,18,21], (size: number) => {
        Button(size + ' 字').fbtn().backgroundColor(this.readingSize === size ? '#dbdfb8' : '#fff9eb')
          .onClick(() => { this.readingSize = size; this.remember('size',size) })
      })
    }
    Text('每个普通的今天，都值得被保存。').fontSize(this.readingSize).fontFamily(this.serif)
      .fontColor(this.ink).margin({ top: 14 }).width('100%')
    this.ShelfTitle('手账纸色')
    Row({ space: 8 }) {
      ForEach(['原色','青瓷','樱粉'], (label: string, n: number) => {
        Button(label).fbtn().backgroundColor(this.papers[n]).onClick(() => { this.paperMode = n; this.remember('theme',n) })
      })
    }
    }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
    this.ShelfTitle('本地提醒')
    ForEach([this.notices.toString()], (key: string) => {
      this.Box(this.notices ? '提醒已开启' : '提醒已关闭', '每日提醒记录，另安排今天的未完成任务与近期到期信件。系统限制下优先安排最近 8 个日期。')
    }, (key: string) => key)
    TextInput({ text: this.alarm, placeholder: '21:00' }).maxLength(5).fInput().margin({ top: 9 })
      .onChange((value: string) => { this.alarm = value })
    this.CharCount(this.alarm, 5)
    Row({ space: 8 }) {
      Button(this.notices ? '更新时间' : '开启提醒').fbtn().enabled(!this.scheduling).onClick(() => { this.schedule() })
      Button('关闭全部').fbtn().enabled(!this.scheduling).onClick(() => { this.schedule(false) })
    }.margin({ top: 9 })
    Button('隐私与 PIN').fbtn().margin({ top: 18 }).onClick(() => { this.view = 11 })
  }

  @Builder
  Shelf() {
    Column() {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.shelves, (title: string, n: number) => {
          Button(title).fbtn().fontColor(this.shelf === n ? this.green : this.ink)
            .backgroundColor(this.shelf === n ? '#e5e8d2' : '#fff9eb').borderRadius(18).margin({ right: 4, top: 4 })
            .padding({ left: 9, right: 9 }).height(34).onClick(() => { this.openShelf(n) })
        })
      }
      if (this.shelf === 0) { this.Companion() }
      else if (this.shelf === 1) { this.Mailbox() }
      else if (this.shelf === 2) { this.Study() }
      else if (this.shelf === 3) { this.ReviewDays() }
      else if (this.shelf === 4) { this.Organize() }
      else { this.OptionsPage() }
    }.width('100%').padding({ bottom: 16 })
  }

  @Builder
  Home() {
    Column() {
      this.Hero(this.homeHeroHeight())
      Column({ space: 7 }) {
        Row() {
          Text('记下此刻').fontSize(22).fontFamily(this.serif).fontColor(this.ink).layoutWeight(1)
          Text('一句话就好').fontSize(12).fontColor(this.green)
        }.width('100%')
        Row({ space: 8 }) {
          TextInput({ text: this.quickText, placeholder: '这一刻，想留住什么？' }).fInput().maxLength(1200)
            .layoutWeight(1).onChange((v: string) => { this.quickText = v })
          Button('存下').fbtn().backgroundColor(this.green).fontColor('#fff9eb')
            .enabled(this.ready && !this.working && this.quickText.trim().length > 0)
            .onClick(() => { this.quickSave() })
        }.width('100%')
        this.CharCount(this.quickText, 1200)
        Row() {
          Text('其他信息都可以之后补').fontSize(12).fontColor(this.muted).layoutWeight(1)
          Button('写完整日记 ›').fbtn().onClick(() => { this.edit() })
        }.width('100%')
        if (this.hasDraft) {
          Button('继续未完成的草稿').fbtn().width('100%').onClick(() => { this.openShelf(4) })
        }
      }.width('96%').padding(12).margin({ top: 9, bottom: 9 }).backgroundColor('#fff9eb')
        .border({ width: 1, color: '#d6c39d' }).borderRadius(13)

      Row() {
        Column() {
          Row() {
            Image($rawfile('replica/tasks-ink.png')).width(145).height(30).objectFit(ImageFit.Contain)
              .accessibilityText('今日任务')
            Blank()
            Text(this.doneToday().toString() + '/' + tasksForDay(this.book, this.today).length.toString() + ' · 管理')
              .fontSize(12).fontColor('#6b4a2c').decoration({ type: TextDecorationType.Underline })
              .onClick((): void => { this.view = 4; this.message = '' })
          }.width('100%').height(36).padding({ bottom: 5 }).border({ width: { bottom: 1 }, color: '#b79b73' })

          if (tasksForDay(this.book, this.today).length === 0) {
            Row({ space: 8 }) {
              Text('今天还没有任务。').fontSize(13).fontColor(this.muted)
              Button('添加任务').fontSize(12).fontColor('#513824').backgroundColor('#fff9eb')
                .border({ width: 1, color: '#d6b98b' }).borderRadius(8).height(35)
                .onClick((): void => { this.view = 4; this.message = '' })
            }.width('100%').height(50)
          }

          ForEach(tasksForDay(this.book, this.today), (task: DailyTask): void => {
            Row({ space: 8 }) {
              Image($rawfile('replica/' + this.taskIcon(task.label) + '-soft.png')).width(36).height(30).blendMode(BlendMode.MULTIPLY)
                .objectFit(ImageFit.Contain)
              Text(task.label).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.ink).layoutWeight(1)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(task.doneOn === this.today ? '✓' : '').fontSize(13).fontColor('#fff8e6').width(22).height(22)
                .textAlign(TextAlign.Center)
                .backgroundColor(task.doneOn === this.today ? '#718452' : Color.Transparent)
                .border({ width: 1.5, color: task.doneOn === this.today ? '#718452' : '#a38459' }).borderRadius(11)
            }.width('100%').height(48).border({ width: { bottom: 1 }, color: '#d4bb95' })
              .onClick((): void => { this.flipTask(task.id) })
          }, (task: DailyTask): string => task.id + task.label + (task.doneOn === this.today ? '-done' : '-open'))


        }.width('100%').padding({ left: 10, right: 10, top: 8, bottom: 10 })
          .backgroundColor('#fff0d5').border({ width: 1, color: '#d4af7c' })
          .borderRadius({ topLeft: 8, topRight: 5, bottomLeft: 4, bottomRight: 9 })
          .shadow({ radius: 2, color: '#2CB7844E', offsetX: 1, offsetY: 2 })
      }.width('100%').padding({ left: 9, right: 9 }).margin({ top: -4 })
      if (this.publicEntries().length > 0) {
        Column({ space: 6 }) {
          Row() {
            Text('前些日子的回忆').fontSize(20).fontFamily(this.serif).fontColor(this.ink).layoutWeight(1)
            Button('回看 ›').fbtn().onClick(() => { this.changeTab(1) })
          }.width('100%')
          Text(this.publicEntries()[0].title).fontSize(17).fontColor(this.ink).width('100%').maxLines(1)
          Text(this.publicEntries()[0].body).fontSize(13).fontColor(this.muted).width('100%').maxLines(2)
        }.width('96%').padding(12).margin({ top: 9 }).backgroundColor('#fff9eb')
          .border({ width: 1, color: '#d6c39d' }).borderRadius(13)
          .onClick(() => { this.changeTab(1) })
      }
    }.width('100%')
  }

  @Builder
  Intro() {
    Column() {

      Image($rawfile('archives-morning.webp')).width('100%').aspectRatio(1.5).objectFit(ImageFit.Cover).borderRadius(13)
      Text('欢迎来到小屋').fontSize(27).fontFamily(this.serif).fontColor(this.ink).width('100%').textAlign(TextAlign.Center).margin({ top: 16 })
      Text('这里收集每一个普通却值得记住的今天。').fontSize(14).fontColor(this.ink).width('100%').margin({ top: 8 })
      Column() {
        Text('「我是档案管理员。才、才不是专门等你的。」').fontSize(14).lineHeight(22).fontColor(this.ink).width('100%')
      }.width('100%').padding(13).margin({ top: 10 }).backgroundColor('#fff1d4')
        .border({ width: { left: 4, top: 1, right: 1, bottom: 1 }, color: '#bc9049' }).borderRadius(4)
      Button('认识管理员').fontSize(14).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(10).width('100%').height(44).margin({ top: 12 })
        .onClick((): void => {
          this.profileFromMe = false
          this.nicknameText = this.book.nickname
          this.keeperText = this.book.keeper
          this.view = 5
        })
      Button('先开始记录 · 不填资料').fbtn().width('100%').margin({ top: 8 })
        .enabled(this.ready && !this.working).onClick(() => { this.startWithoutProfile() })
      Text('无需注册，基础记录离线可用。称呼可以稍后在「我的」修改。').fontSize(12)
        .fontColor(this.muted).width('100%').margin({ top: 8 })
    }.width('100%')
  }

  @Builder
  ProfileInit() {
    Column() {

      if (this.profileFromMe) {
        Row({ space: 12 }) { this.ChosenPortrait(76); Text('我的资料').fontSize(22).fontFamily(this.serif).fontColor(this.ink) }.width('100%').margin({ bottom: 18 })
      }
      Text('我的昵称').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
      TextInput({ placeholder: '例如：见习记录员（最多 18 字）', text: this.nicknameText }).maxLength(18).fInput().margin({ top: 5 })
        .onChange((value: string): void => { this.nicknameText = value })
      this.CharCount(this.nicknameText, 18)
      Text('管理员名字').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%').margin({ top: 11 })
      TextInput({ text: this.keeperText }).maxLength(18).fInput().margin({ top: 5 })
        .onChange((value: string): void => { this.keeperText = value })
      this.CharCount(this.keeperText, 18)
      Button('保存并继续').fontSize(14).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(10).width('100%').height(44)
        .margin({ top: 12 }).enabled(!this.working)
        .onClick((): void => { this.commitProfile() })
      if (!this.profileFromMe && !this.book.nickname) {
        Button('暂不设置，先记录').fbtn().width('100%').margin({ top: 8 })
          .enabled(this.ready && !this.working).onClick(() => { this.startWithoutProfile() })
      }
    }.width('100%')
  }

  @Builder
  Dialogue() {
    Column() {

      Button('离线对话').fbtn().width('100%').onClick(() => { this.view = 7; this.dialogueIndex = 0 })
    Button('与星璃自由聊天 · AI').fbtn().margin({bottom:8}).onClick(() => {this.openAIChat()})
      this.Hero(this.secondaryHeroHeight())
      Row({ space: 10 }) {
        ForEach([this.dialogueFace()], (face: string): void => {
          this.Face(face, 46, true)
        }, (face: string): string => face)
        Text(this.book.keeper + '：「' + this.chatLine() + '」').fontSize(14).lineHeight(22).fontColor(this.ink).layoutWeight(1)
      }.width('100%').padding(13).margin({ top: 10 }).backgroundColor('#fff1d4')
        .border({ width: { left: 4, top: 1, right: 1, bottom: 1 }, color: '#bc9049' }).borderRadius(4)
      Flex({ wrap: FlexWrap.Wrap }) {
        if (this.dialogueIndex === 3) {
          Button('再摸一下').fbtn().fontSize(13).margin({ right: 6, top: 6 })
            .onClick((): void => { this.dialogueIndex = 6 })
          Button('道歉').fbtn().fontSize(13).margin({ right: 6, top: 6 })
            .onClick((): void => { this.dialogueIndex = 7 })
          Button('换个话题').fbtn().fontSize(13).margin({ top: 6 })
            .onClick((): void => { this.dialogueIndex = 0 })
        } else {
          ForEach(['今天很开心', '今天有点累', '摸摸头', '讲个故事', '道个歉'], (caption: string, index: number): void => {
            Button(caption).fbtn().fontSize(13).margin({ right: 6, top: 6 })
              .onClick((): void => { this.dialogueIndex = index + 1 })
          }, (caption: string): string => caption)
        }
      }.width('100%').margin({ top: 6 })
    }.width('100%')
  }

  @Builder
  Tasks() {
    Column() {

      Column({ space: 10 }) {
        Row() {
          Text('今天的任务').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.ink).layoutWeight(1)
          Text(this.doneToday() + '/' + tasksForDay(this.book, this.today).length + ' 已完成').fontSize(12).fontColor(this.green)
        }.width('100%')
        Progress({ value: this.doneToday(), total: Math.max(1,tasksForDay(this.book, this.today).length) })
          .color('#768b59').backgroundColor('#e5d7bb').width('100%').height(7)
        Text('不完成不会扣经验').fontSize(12).fontColor(this.muted).width('100%')
        Button('开始专注').fbtn().width('100%').onClick(() => { this.openShelf(2) })
      }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
      Flex({ wrap: FlexWrap.Wrap }) {
        Button('添加任务').fontSize(13).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(9).height(34)
          .margin({ right: 6, top: 6 })
          .onClick((): void => { this.taskId = ''; this.taskLabel = ''; this.taskRepeat = true; this.view = 14 })
        Button('领取推荐：读十分钟书').fbtn().fontSize(12).margin({ right: 6, top: 6 })
          .onClick((): void => { this.commitTask('读十分钟书') })
        Button('领取推荐：散步五分钟').fbtn().fontSize(12).margin({ right: 6, top: 6 })
          .onClick((): void => { this.commitTask('散步五分钟') })
      }.width('100%')

      if (tasksForDay(this.book, this.today).length === 0) {
        this.Box('今天的清单还是空白', '可以添加自己的小目标。')
      }
      ForEach(tasksForDay(this.book, this.today), (task: DailyTask): void => {
        Column({ space: 5 }) {
          Row({ space: 9 }) {
            Image($rawfile('replica/' + this.taskIcon(task.label) + '-soft.png')).width(30).height(30).objectFit(ImageFit.Contain)
            Text(task.label).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.ink).layoutWeight(1)
            Text(task.doneOn === this.today ? '✓' : '○').fontColor(this.green).fontSize(20)
          }.width('100%')
          Row({ space: 6 }) {
            Button(task.doneOn === this.today ? '撤销完成' : '完成').fbtn().fontSize(12).height(30)
              .onClick((): void => { this.flipTask(task.id) })
            Button('编辑').fbtn().fontSize(12).height(30)
              .onClick((): void => {
                this.taskId = task.id
                this.taskLabel = task.label
                this.taskRepeat = task.repeat
                this.view = 14
              })
            Button('删除').fbtn().fontSize(12).height(30).fontColor('#852e28')
              .onClick((): void => {
                if (this.taskDeleteId === task.id) {
                  this.taskDeleteId = ''
                  this.saveBook(deleteTask(this.book, task.id))
                } else {
                  this.taskDeleteId = task.id
                }
              })
            Text(task.repeat ? '每日重复' : '仅今天').fontSize(11).fontColor(this.muted)
          }.width('100%').alignItems(VerticalAlign.Center)
          if (this.taskDeleteId === task.id) {
            Text('再点一次「删除」确认移除').fontSize(11).fontColor('#852e28').width('100%')
          }
        }.width('100%').padding(12).margin({ top: 10 }).backgroundColor('#fff9eb')
          .border({ width: 1, color: '#d6c39d' }).borderRadius(11)
      }, (task: DailyTask): string => task.id + (task.doneOn === this.today ? '1' : '0') + this.taskDeleteId)
    }.width('100%')
  }

  @Builder
  TaskEdit() {
    Column() {

      Text('任务名称（最多 ' + MAX_TASK_LABEL_LENGTH + ' 字）').fontSize(13).fontWeight(FontWeight.Bold)
        .fontColor(this.ink).width('100%')
      TextInput({ text: this.taskLabel }).maxLength(MAX_TASK_LABEL_LENGTH).fInput().margin({ top: 5 })
        .onChange((value: string): void => { this.taskLabel = value })
      this.CharCount(this.taskLabel, MAX_TASK_LABEL_LENGTH)
      Row({ space: 8 }) {
        Checkbox({ name: 'taskRepeat', group: 'task' }).select(this.taskRepeat).width(18).height(18)
          .onChange((checked: boolean): void => { this.taskRepeat = checked })
        Text('每日重复').fontSize(13).fontColor(this.ink)
      }.width('100%').margin({ top: 12 }).alignItems(VerticalAlign.Center)
      Button('保存任务').fontSize(14).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(10).width('100%')
        .height(44).margin({ top: 14 }).enabled(!this.working)
        .onClick((): void => { this.commitTask() })
    }.width('100%')
  }

  @Builder
  RecordCard(entry: Diary) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text((entry.favorite ? '✦ ' : '') + entry.title).fontSize(19).fontFamily(this.serif).fontColor(this.ink)
          .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('›').fontSize(20).fontColor(this.muted)
      }.width('100%')
      Text(entry.date + ' · ' + entry.mood + ' · ' + entry.weather).fontSize(12).fontColor(this.muted).width('100%')
      Row({ space: 10 }) {
        Column({ space: 5 }) {
          if (entry.body.length > 0) {
            Text(entry.body).fontSize(14).lineHeight(22).fontColor(this.ink).width('100%')
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (entry.photoId.length > 0) {
            Text('图片 ' + photos(entry.photoId).length + ' 张').fontSize(12).fontColor(this.green).width('100%')
          }
        }.layoutWeight(1)
        if (entry.photoId.length > 0 && this.vaultReady) {
          PublicRecordThumb({ photoId: photos(entry.photoId)[0] })
        }
      }.width('100%')
    }.width('100%').padding(14).margin({ top: 8 }).backgroundColor('#fff9eb')
      .border({ width: 1, color: '#d6c39d' }).borderRadius(12)
      .accessibilityText('查看档案 ' + entry.title).onClick(() => { this.open(entry) })
  }

  @Builder
  GroupedRecords(entries: Diary[]) {
    ForEach(entries, (entry: Diary, index: number) => {
      if (index === 0 || entries[index-1].date !== entry.date) {
        Text(entry.date).fontSize(12).fontColor(this.muted).width('100%').margin({ top: 13, bottom: 2 })
      }
      this.RecordCard(entry)
    }, (entry: Diary) => entry.id + entry.date + entry.title + entry.favorite + entry.photoId)
  }

  @Builder
  LockedCard(entry: PrivateEntry) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text('🔒 私密存档').fontSize(16).fontWeight(FontWeight.Bold).fontColor('#3f3327').layoutWeight(1)
        Button('解锁').height(38).fontSize(14).padding({ left: 12, right: 12 }).backgroundColor('#fff9eb')
          .fontColor(this.ink).border({ width: 1, color: '#d6c39d' }).borderRadius(8).enabled(this.vaultReady && !this.working)
          .onClick((): void => { this.reveal(entry.id) })
      }.width('100%')
      Text('内容已隐藏').fontSize(12).fontColor('#6d5a48').width('100%')
    }.width('100%').constraintSize({ minHeight: 89 }).padding(12).margin({ top: 14 }).backgroundColor('#e9dac0')
      .border({ width: { left: 4, top: 1, right: 1, bottom: 1 }, color: '#c9b48c' })
      .borderColor({ left: '#8b7861', top: '#c9b48c', right: '#c9b48c', bottom: '#c9b48c' })
      .borderRadius({ topLeft: 5, topRight: 13, bottomLeft: 5, bottomRight: 11 })
      .shadow({ radius: 2, color: '#22AD7F4C', offsetX: 1, offsetY: 2 })
  }

  private archiveMonthCount(): number {
    const month: string = this.today.slice(0, 7)
    return this.book.diaries.filter((entry: Diary): boolean => entry.date.slice(0, 7) === month).length
  }

  @Builder
  ArchiveCount(value: string, title: string) {
    Column({ space: 2 }) {
      Text(value).fontSize(23).fontWeight(FontWeight.Bold).fontColor(this.green).maxLines(1)
      Text(title).fontSize(11).fontColor(this.muted).maxLines(1)
    }.layoutWeight(1).alignItems(HorizontalAlign.Center).padding({ top: 8, bottom: 8 })
  }

  @Builder
  ArchiveShortcut(label: string, icon: string, onTap: () => void) {
    Button() {
      Column({ space: 3 }) {
        Image($rawfile('replica/archive/' + icon + '.svg')).width(25).height(23).objectFit(ImageFit.Contain)
        Text(label).fontSize(12).fontColor(this.ink).fontWeight(FontWeight.Medium).maxLines(1)
      }.width('100%').height('100%').justifyContent(FlexAlign.Center)
    }.layoutWeight(1).height(58).padding(0).backgroundColor('#fff7e5')
      .border({ width: 1, color: '#e2ceb0' }).borderRadius(10).accessibilityText(label).onClick(onTap)
  }

  @Builder
  ArchiveUtility(label: string, description: string, icon: string, onTap: () => void) {
    Button() {
      Row({ space: 7 }) {
        Image($rawfile('icons/' + icon + '.png')).width(28).height(26).objectFit(ImageFit.Contain).blendMode(BlendMode.MULTIPLY)
        Column({ space: 3 }) {
          Text(label).fontSize(12).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%').maxLines(1)
          Text(description).fontSize(10).fontColor(this.muted).width('100%').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text('›').fontSize(16).fontColor(this.muted)
      }.width('100%').height('100%').padding({ left: 8, right: 8 })
    }.layoutWeight(1).height(53).padding(0).backgroundColor('#f1e4cc')
      .border({ width: 1, color: '#e0ccaa' }).borderRadius(10).accessibilityText(label).onClick(onTap)
  }

  @Builder
  ArchiveWelcome() {
    Column({ space: 9 }) {
      Row({ space: 12 }) {
        Column({ space: 5 }) {
          Text('时光档案馆').fontSize(11).letterSpacing(1).fontWeight(FontWeight.Bold).fontColor('#9b7748').width('100%')
          Text('我的回忆').fontSize(25).fontFamily(this.serif).fontColor(this.ink).width('100%')
          Text('把今天收进书页里。').fontSize(13).fontColor(this.muted).width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Image($rawfile('replica/books-soft.png')).width(76).height(53).objectFit(ImageFit.Contain)
      }.width('100%').alignItems(VerticalAlign.Center)
      Row() {
        this.ArchiveCount(this.book.diaries.length.toString(), '公开档案')
        Column().width(1).height(28).backgroundColor('#ddcdb0')
        this.ArchiveCount(this.archiveMonthCount().toString(), '本月存档')
        Column().width(1).height(28).backgroundColor('#ddcdb0')
        this.ArchiveCount(this.favoriteEntries().length.toString(), '重要回忆')
      }.width('100%').backgroundColor('#f7ebd2').borderRadius(9)
      Button('＋ 新建档案').fontSize(15).fontWeight(FontWeight.Medium).fontColor('#fff9eb')
        .width('100%').height(42).backgroundColor(this.green).borderRadius(9)
        .enabled(this.ready && !this.working).onClick(() => { this.edit() })
    }.width('100%').padding(14).backgroundColor('#fff5df')
      .border({ width: 1, color: '#d9bf91' }).borderRadius(13)
      .shadow({ radius: 2, color: '#20A77E48', offsetX: 1, offsetY: 2 })
  }

  @Builder
  ArchiveEmpty() {
    Column({ space: 6 }) {
      Row() {
        Image($rawfile('replica/books-soft.png')).width(35).height(26).objectFit(ImageFit.Contain).opacity(0.74)
        Blank()
        Text('第 01 页').fontSize(11).fontColor('#a38459').backgroundColor('#f6e8c7')
          .borderRadius(5).padding({ left: 8, right: 8, top: 4, bottom: 4 })
      }.width('100%').alignItems(VerticalAlign.Center)
      Image($rawfile('xingli-tea.png')).width(106).height(106).objectFit(ImageFit.Contain)
      Text(this.hasDraft ? '有一页还没写完' : '还没有留下第一篇回忆')
        .fontSize(19).fontFamily(this.serif).fontColor(this.ink).textAlign(TextAlign.Center).width('100%')
      Text(this.hasDraft ? '接着写吧，我替你守着这页。' : '今天不必特别，值得记住的小事就好。')
        .fontSize(13).lineHeight(20).fontColor(this.muted).textAlign(TextAlign.Center).width('100%')
      Button(this.hasDraft ? '继续草稿' : '写下第一篇').fontSize(13).fontWeight(FontWeight.Medium)
        .fontColor(this.green).backgroundColor('#f9efda').height(36).border({ width: 1, color: '#b8bd96' })
        .borderRadius(18).padding({ left: 20, right: 20 }).margin({ top: 3 })
        .enabled(this.ready && !this.working).onClick(() => {
          if (this.hasDraft) { this.openShelf(4) } else { this.edit() }
        })
    }.width('100%').alignItems(HorizontalAlign.Center).padding({ left: 14, right: 14, top: 10, bottom: 16 })
      .backgroundColor('#fff9eb').border({ width: 1, color: '#dfcca8' }).borderRadius(13)
  }

  @Builder
  Records() {
    Column({ space: 12 }) {
      this.ArchiveWelcome()
      Row({ space: 8 }) {
        this.ArchiveShortcut('日历', 'calendar', () => { this.message = ''; this.view = 6 })
        this.ArchiveShortcut('筛选', 'filter', () => {
          this.query = ''
          this.filterMood = ''
          this.filterDate = ''
          this.message = ''
          this.searchFromCalendar = false
          this.view = 13
        })
        this.ArchiveShortcut('重要回忆', 'favorite', () => { this.message = ''; this.view = 12 })
      }.width('100%')
      Row({ space: 8 }) {
        this.ArchiveUtility(this.hasDraft ? '继续草稿' : '草稿与回收站',
          this.hasDraft ? '接着上次写' : '整理未完书页', 'save', () => { this.openShelf(4) })
        this.ArchiveUtility('往日回忆', '翻一翻旧时光', 'books', () => { this.openShelf(3) })
      }.width('100%')
      Row({ space: 6 }) {
        Column().width(7).height(7).backgroundColor('#a98452').borderRadius(4)
        Text('记下的日子').fontSize(19).fontFamily(this.serif).fontColor(this.ink).layoutWeight(1)
        Text(this.publicEntries().length.toString() + ' 篇公开档案').fontSize(11).fontColor(this.muted)
      }.width('100%').alignItems(VerticalAlign.Center).margin({ top: 2 })
      if (this.publicEntries().length + this.book.privateEntries.length === 0) {
        this.ArchiveEmpty()
      } else {
        Column() {
          ForEach(this.book.privateEntries, (entry: PrivateEntry): void => { this.LockedCard(entry) },
            (entry: PrivateEntry): string => entry.id)
          this.GroupedRecords(this.publicEntries())
          if (this.publicEntries().length === 0) {
            this.Box('暂无公开档案', '私密档案仍按原方式解锁；也可以新建一篇公开回忆。')
          }
        }.width('100%')
      }
    }.width('100%')
  }

  @Builder
  Favorites() {
    Column() {

      this.GroupedRecords(this.favoriteEntries())
      if (this.favoriteEntries().length === 0) {
        this.Box('没有找到档案', '试试新建记录，或换一个筛选条件。')
      }
    }.width('100%')
  }

  @Builder
  Search() {
    Column() {

      Text('关键词').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
      TextInput({ placeholder: '标题、正文、标签', text: this.query }).fInput().margin({ top: 5 })
        .onChange((value: string): void => { this.query = value })
      Row({ space: 10 }) {
        Column({ space: 5 }) {
          Text('心情').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
          Select(this.filterMoodOptions()).selected(this.filterMoodIndex())
            .value(this.filterMood.length === 0 ? '全部' : this.filterMood).width('100%')
            .onSelect((index: number): void => { this.filterMood = index === 0 ? '' : this.moods()[index - 1] })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Column({ space: 5 }) {
          Text('日期').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
          TextInput({ placeholder: '2026-12-18', text: this.filterDate }).fInput()
            .onChange((value: string): void => { this.filterDate = value })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('100%').margin({ top: 11 })
      Button('应用筛选').fbtn().margin({ top: 11 }).onClick((): void => { this.message = '' })
      this.GroupedRecords(this.searchEntries())
      if (this.searchEntries().length === 0) {
        this.Box('没有找到档案', '试试新建记录，或换一个筛选条件。')
      }
    }.width('100%')
  }

  @Builder
  Calendar() {
    Column() {

      Text('颜色标记公开记录的心情，点击日期查看当天记录。').fontSize(12).fontColor(this.muted)
      Row({ space: 8 }) {
        Button('‹').fbtn().onClick((): void => { this.calendarMonth = nextMonth(this.calendarMonth, -1) })
        Text(this.calendarMonth).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.ink)
          .layoutWeight(1).textAlign(TextAlign.Center)
        Button('›').fbtn().onClick((): void => { this.calendarMonth = nextMonth(this.calendarMonth, 1) })
      }.width('100%')
      Grid() {
        ForEach(['日', '一', '二', '三', '四', '五', '六'], (day: string): void => {
          GridItem() {
            Text(day).fontSize(11).fontColor(this.muted).width('100%').textAlign(TextAlign.Center)
          }
        }, (day: string): string => day)
        ForEach(calendarCells(this.calendarMonth), (cell: string, index: number): void => {
          GridItem() {
            if (cell.length > 0) {
              Column({ space: 4 }) {
                Text(Number(cell.slice(8)).toString()).fontSize(14).fontColor(this.ink).maxLines(1)
                if (this.dayMood(cell)) {
                  Row().width(7).height(7).backgroundColor(this.moodColor(cell)).borderRadius(4)
                }
              }.height(43).width('100%').justifyContent(FlexAlign.Center).backgroundColor('#fff9eb')
                .border({ width: cell === this.today ? 2 : 1, color: cell === this.today ? this.green : '#d6c39d' }).borderRadius(8)
                .accessibilityText(cell + ' ' + this.dayMood(cell))
                .onClick((): void => {
                  this.query = ''
                  this.filterMood = ''
                  this.searchFromCalendar = true
                this.filterDate = cell
                  this.view = 13
                })
            }
          }
        }, (cell: string, index: number): string => index.toString() + cell)
      }.columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr').columnsGap(3).rowsGap(4).width('100%').height(325).margin({ top: 8 })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(MOODS, (mood: string, idx: number) => {
          Row({ space: 4 }) {
            Row().width(7).height(7).borderRadius(4).backgroundColor(['#f8d686','#c5dabf','#f6b894','#c3d4e6','#e9a093','#d1c7dc','#dfbfa3','#d8d5cd'][idx])
            Text(mood).fontSize(11).fontColor(this.muted)
          }.margin({ right: 10, bottom: 5 })
        })
      }.width('100%').margin({ top: 8 })
      Text('点击日期筛选。加锁档案不在日历上标记。').fontSize(12).fontColor(this.muted).width('100%').margin({ top: 6 })
    }.width('100%')
  }

  @Builder
  DiscardPrompt() {
    Text('还有未保存的内容。确定离开吗？').fontSize(13).fontColor('#7a352f').width('100%').margin({ top: 10 })
    Row({ space: 8 }) {
      Button('继续编辑').fbtn().onClick((): void => { this.discard = false; this.pendingTab = -1 })
      Button('放弃修改').fbtn().fontColor('#852e28').onClick((): void => { this.discardDraft() })
    }.width('100%').margin({ top: 6 })
  }

  @Builder
  CharCount(value: string, max: number) {
    Text(value.length.toString() + ' / ' + max.toString()).fontSize(11)
      .fontColor(value.length >= max ? '#9b4a40' : this.muted).textAlign(TextAlign.End).width('100%')
  }

  @Builder
  DraftPage() {
    Column() {

      if (this.discard) {
        this.DiscardPrompt()
      } else if (this.editPrivate && !this.vaultOpen) {
        if (this.draftLocked) {
          Text('草稿已锁定。输入 PIN 继续编辑，返回可放弃修改。').fontSize(13).fontColor(this.muted).width('100%')
        }
        this.PinPanel()
        if (!this.draftLocked && this.editingId.length === 0) {
          Button('取消加锁，返回编辑').fbtn().margin({ top: 8 }).enabled(!this.working)
            .onClick((): void => {
              this.clearPinInputs()
              this.message = ''
              this.editPrivate = false
              this.changed()
            })
        }
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(['学习', '复盘', '感恩', '灵感'], (label: string, index: number) => {
            Button(label).fbtn().borderRadius(18).margin({ right: 5, bottom: 9 }).onClick(() => { this.template(index) })
          })
        }.width('100%')
        if (this.chatDraftNotice) {
          this.Box('聊天草稿', '请检查、编辑后再保存；聊天原文不会自动归档。')
          if (hasMatchingPublicBody(this.book, this.bodyText)) {
            this.Box('可能已经存过', '公开档案中已有相同正文。可以返回回看，也可以修改后保存；需要重复记录时仍可手动保存。')
          }
        }
        Text('标题（选填）').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
        TextInput({ placeholder: '给这一天留个名字（最多 48 字）', text: this.titleText }).maxLength(48).fInput().margin({ top: 5 })
          .onChange((value: string): void => { if (this.titleText !== value) { this.titleText = value; this.changed() } })
        this.CharCount(this.titleText, 48)
        Text('今天发生了什么？').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%').margin({ top: 11 })
        TextArea({ placeholder: '写下想留下的片段（最多 1200 字）', text: this.bodyText }).height(240).maxLength(1200).fArea().lineHeight(30).margin({ top: 5 })
          .onChange((value: string): void => { if (this.bodyText !== value) { this.bodyText = value; this.changed() } })
        this.CharCount(this.bodyText, 1200)
        Row() {
          Text('日记正文').fontSize(12).fontColor(this.muted).layoutWeight(1)
          Button('暂存草稿').fbtn().enabled(this.dirty && this.vaultReady && !this.working).onClick(() => {
            this.cacheDraft(++this.draftSerial)
            this.flash('正在将草稿加密保存到本机。')
          })
        }.width('100%').margin({ top: 5 })
        Button(this.editorMore ? '收起心情、天气、标签与日期 ▲' : '心情、天气、标签与日期（选填） ▼').fbtn().width('100%').margin({top:8}).onClick(() => { this.editorMore = !this.editorMore })
        if (this.editorMore) {
        Row({ space: 10 }) {
          Column({ space: 5 }) {
            Text('心情').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
            Select(this.moodOptions()).selected(this.moods().indexOf(this.moodText)).value(this.moodText).width('100%')
              .onSelect((index: number): void => { if (this.moodText !== this.moods()[index]) { this.moodText = this.moods()[index]; this.changed() } })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Column({ space: 5 }) {
            Text('天气').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
            Select(this.weatherOptions()).selected(WEATHER.indexOf(this.weatherText)).value(this.weatherText).width('100%')
              .onSelect((index: number): void => { if (this.weatherText !== WEATHER[index]) { this.weatherText = WEATHER[index]; this.changed() } })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').margin({ top: 11 })
        Row({ space: 6 }) {
          TextInput({ text: this.customMood, placeholder: '自定义心情（最多 10 字）' }).fInput().layoutWeight(1).maxLength(10)
            .onChange((value: string) => { this.customMood = value })
          Button('设为心情').fbtn().onClick(() => { this.setMood() })
        }.margin({ top: 8 })
        this.CharCount(this.customMood, 10)
        Text('标签').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%').margin({ top: 11 })
        TextInput({ placeholder: '学习, 游戏（最多 80 字）', text: this.tagText }).maxLength(80).fInput().margin({ top: 5 })
          .onChange((value: string): void => { if (this.tagText !== value) { this.tagText = value; this.changed() } })
        this.CharCount(this.tagText, 80)
        Row({ space: 10 }) {
          Column({ space: 5 }) {
            Text('记录日期（10 位）').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
            TextInput({ text: this.dateText }).maxLength(10).fInput()
              .onChange((value: string): void => { if (this.dateText !== value) { this.dateText = value; this.changed() } })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Column({ space: 5 }) {
            Text('时间（5 位）').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
            TextInput({ text: this.timeText }).maxLength(5).fInput()
              .onChange((value: string): void => { if (this.timeText !== value) { this.timeText = value; this.changed() } })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').margin({ top: 11 })
        }
        Text('图片 · ' + photos(this.attachmentId).length + '/4　每张不超过 3 MB').fontSize(13).fontColor(this.ink).margin({ top: 10 })
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(photos(this.attachmentId), (id: string, index: number) => {
            Button('移除第 ' + (index + 1) + ' 张').fbtn().margin({ right: 6, top: 5 }).enabled(!this.working)
              .onClick(() => {
                this.attachmentId = photos(this.attachmentId).filter((x: string): boolean => x !== id).join(',')
                this.changed()
              })
          }, (id: string, index: number) => id + index)
          Button('添加图片').fbtn().margin({ top: 5 })
            .enabled(this.vaultReady && !this.working && photos(this.attachmentId).length < 4).onClick(() => { this.pick() })
        }
        Row({ space: 8 }) {
          Checkbox({ name: 'fav', group: 'entry' }).select(this.favorite).width(18).height(18)
            .onChange((checked: boolean): void => { if (this.favorite !== checked) { this.favorite = checked; this.changed() } })
          Text('标记为重要回忆').fontSize(13).fontColor(this.ink)
        }.width('100%').margin({ top: 10 }).alignItems(VerticalAlign.Center)
        Row({ space: 8 }) {
          Checkbox({ name: 'locked', group: 'entry' }).select(this.editPrivate)
            .enabled(this.editingId.length === 0 && this.vaultReady).width(18).height(18)
            .onChange((checked: boolean): void => { if (this.editPrivate !== checked) { this.editPrivate = checked; this.changed() } })
          Text('单独加锁').fontSize(13).fontColor(this.ink)
        }.width('100%').margin({ top: 10 }).alignItems(VerticalAlign.Center)
        if (this.message.length > 0) {
          Text(this.message).fontSize(13).fontColor('#7a352f').width('100%').margin({ top: 8 })
        }
      }
    }.width('100%')
  }

  @Builder
  Detail() {
    Column() {

      if (this.privacyAction) {
        if (this.confirmPublic) {
          Text('确认转为公开？正文和图片将无需 PIN 即可查看，档案将出现在搜索、日历与统计中。')
            .fontSize(14).fontColor('#852e28').width('100%')
          Button('确认转为公开').fbtn().enabled(!this.working).margin({ top: 10 })
            .onClick((): void => { this.convertRecord() })
        } else {
          Text(this.recordPrivate ? '转为公开前，请再次验证 PIN。' : '为这篇档案及其图片加锁。')
            .fontSize(14).fontColor(this.ink).width('100%').margin({ bottom: 10 })
          this.PinPanel()
        }
        Button('取消').fbtn().enabled(!this.working).margin({ top: 10 }).onClick((): void => { this.back() })
      } else if (this.selected !== undefined) {
        Column({ space: 5 }) {
          Text(this.selTitle()).fontSize(28).fontFamily(this.serif).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
          Text(this.selected.date + ' ' + this.selected.time + ' · ' + this.selected.mood + ' · ' + this.selected.weather)
            .fontSize(12).fontColor(this.muted).width('100%')
          Text(this.selected.body).fontSize(this.readingSize).lineHeight(this.readingSize + 9).fontColor(this.ink).width('100%')
          if (this.selected.photoId) {
            if (this.displayedPhoto !== undefined) {
              Scroll() {
                Image(this.displayedPhoto).objectFit(ImageFit.Contain).width((100 * this.zoom).toString() + '%')
                  .height(220 * this.zoom).onClick(() => { this.zoom = this.zoom === 1 ? 2 : 1 })
              }.scrollable(ScrollDirection.Free).height(220).width('100%')
            }
            Row({ space: 6 }) {
              Button('上一张').fbtn().enabled(this.photoIndex > 0).onClick(() => { this.turnPhoto(-1) })
              Button(this.zoom === 1 ? '放大' : '还原').fbtn().onClick(() => { this.zoom = this.zoom === 1 ? 2 : 1 })
              Button('下一张').fbtn().enabled(this.photoIndex + 1 < photos(this.selected.photoId).length)
                .onClick(() => { this.turnPhoto(1) })
            }
          }
          if (this.selTags().length > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.selTags(), (tag: string): void => {
                Text(tag).fontSize(11).fontColor('#6b4a2c').backgroundColor('#f8e3bd')
                  .border({ width: 1, color: '#bfaa82' }).borderRadius(20)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 }).margin({ right: 5, top: 5 })
              }, (tag: string): string => tag)
            }.width('100%')
          }
        }.width('100%').padding(13).margin({ top: 10 }).backgroundColor('#fff9eb')
          .border({ width: 1, color: '#d6c39d' }).borderRadius(11).alignItems(HorizontalAlign.Start)
        Row({ space: 8 }) {
          Button('编辑').fbtn().enabled(!this.working).onClick((): void => { this.editSelected() })
          Button(this.selFavorite() ? '取消收藏' : '标为重要').fbtn().enabled(!this.working)
            .onClick((): void => { this.toggleFavorite() })
          Button('删除').fbtn().fontColor('#852e28').enabled(!this.working)
            .onClick((): void => { this.confirmDelete = true })
        }.width('100%').margin({ top: 10 })
        if (!this.recordPrivate) {
          Button('导出文字 · Markdown').fbtn().margin({ top: 8 }).enabled(!this.working)
            .onClick(() => { this.exportCurrent() })
          Button('写给星璃看 · AI').fbtn().margin({top:8}).enabled(!this.working)
            .onClick(() => {this.openAIChat()})
        }
        Button(this.recordPrivate ? '转为公开' : '单独加锁').fbtn().margin({ top: 8 })
          .enabled(this.vaultReady && !this.working).onClick((): void => {
            this.confirmDelete = false
            this.message = ''
            this.clearPinInputs()
            this.privacyAction = true
          })
        if (this.confirmDelete) {
          Column({ space: 6 }) {
            Text('确定移到回收站？30 天内可以恢复。').fontSize(13).fontColor('#7a352f').width('100%')
            Row({ space: 8 }) {
              Button('取消').fbtn().enabled(!this.working).onClick((): void => { this.confirmDelete = false })
              Button('确认删除').fbtn().fontColor('#852e28').enabled(!this.working)
                .onClick((): void => { this.remove() })
            }.width('100%')
          }.width('100%').margin({ top: 8 })
        }
      } else {
        this.Box('档案不可查看', '如果档案已加锁，请从时光手账解锁。')
      }
    }.width('100%')
  }

  private selTitle(): string {
    return this.selected !== undefined ? this.selected.title : ''
  }

  @Builder
  PinPanel() {
    Column({ space: 8 }) {
      Text(this.pinSet ? '输入 PIN' : '设置 PIN（6–12 位数字）').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink)
        .width('100%')
      TextInput({ placeholder: '6 到 12 位数字', text: this.pinText }).type(InputType.Password).maxLength(12).fInput()
        .onChange((value: string): void => { this.pinText = value })
      if (!this.pinSet) {
        Text('再输入一次').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
        TextInput({ placeholder: '再输入 6–12 位数字', text: this.pinConfirm }).type(InputType.Password).maxLength(12).fInput()
          .onChange((value: string): void => { this.pinConfirm = value })
      }
      if (this.message.length > 0) {
        Text(this.message).fontSize(13).fontColor('#7a352f').width('100%')
      }
      Button(this.privacyAction ? (this.recordPrivate ? '验证 PIN' : (this.pinSet ? '验证并加锁' : '设置 PIN 并加锁')) :
        (this.pinSet ? '解锁' : '设置 PIN')).fontSize(14).fontColor('#fff8e9').backgroundColor(this.green)
        .borderRadius(9).width('100%').height(40).enabled(!this.working)
        .onClick((): void => { this.submitPin() })
      Text('私密档案使用系统密钥加密保存，离开应用会自动重新锁定。').fontSize(12).fontColor(this.muted).width('100%')
    }.width('100%')
  }

  private badgeIcon(index: number): string {
    return ['save','records','books','leaf','badges','me','home','walk'][index]
  }

  private badgeGoal(index: number): number {
    return [1,3,10,5,30,1,50,100][index]
  }

  private badgeProgress(index: number): number {
    if (index === 1) { return Math.min(3, streak(this.book, this.today)) }
    if (index === 3) { return this.moodCount('开心') }
    if (index === 4) { return publicDays(this.book) }
    if (index === 5) { return this.badgeList()[5].met ? 1 : 0 }
    if (index === 6) { return this.pokeCount }
    return this.book.created
  }

  @Builder
  BadgeCard(b: BadgeInfo, index: number) {
    Column({ space: 6 }) {
      Image($rawfile('icons/' + this.badgeIcon(index) + '.png')).width(46).height(46).objectFit(ImageFit.Contain)
        .borderRadius(12).saturate(b.met ? 1 : 0.1).opacity(b.met ? 1 : 0.68)
      Text(b.label).fontSize(14).fontWeight(FontWeight.Bold).fontColor(b.met ? this.ink : this.muted)
      Text(b.met ? '已获得' : Math.min(this.badgeGoal(index),this.badgeProgress(index)) + '/' + this.badgeGoal(index) + ' · 未解锁')
        .fontSize(12).fontColor(this.muted)
    }.width('48.5%').height(132).justifyContent(FlexAlign.Center).padding(10).margin({ bottom: 10 })
      .backgroundColor(b.met ? '#fff9eb' : '#f2e8d5').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
      .accessibilityText(b.label + ' 查看条件').onClick(() => { this.badgeOpen = index })
  }

  @Builder
  Collection() {
    Column() {
      if (this.badgeOpen >= 0) {
        Column({ space: 10 }) {
          Image($rawfile('icons/' + this.badgeIcon(this.badgeOpen) + '.png')).width(68).height(68).objectFit(ImageFit.Contain)
          Text(this.badge().label).fontSize(27).fontFamily(this.serif).fontColor(this.ink)
          Text(this.badge().met ? '已获得' : '尚未解锁').fontSize(13).fontColor(this.green)
        }.width('100%').padding(24)
        Column({ space: 9 }) {
          Text('获得条件').fontSize(19).fontFamily(this.serif).fontColor(this.ink).width('100%')
          Text(this.badge().rule).fontSize(14).fontColor(this.ink).width('100%')
          Progress({ value: this.badge().met ? this.badgeGoal(this.badgeOpen) : Math.min(this.badgeGoal(this.badgeOpen),this.badgeProgress(this.badgeOpen)),
            total: this.badgeGoal(this.badgeOpen) }).color('#768b59').backgroundColor('#e5d7bb').width('100%')
          Text('经验奖励 +' + (this.badgeOpen >= 6 ? 50 : 30)).fontSize(13).fontColor(this.green).width('100%')
        }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
      } else {
        Column({ space: 10 }) {
          Row() {
            Text('留给自己的小勋章').fontSize(17).fontFamily(this.serif).fontColor(this.ink).layoutWeight(1)
            Text(this.badgeCount() + ' / ' + this.badgeList().length).fontSize(12).fontColor(this.green)
          }.width('100%')
          Progress({ value: this.badgeCount(), total: this.badgeList().length }).color('#768b59').backgroundColor('#e5d7bb').width('100%')
        }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          ForEach(this.badgeList(), (b: BadgeInfo, index: number) => { this.BadgeCard(b, index) }, (b: BadgeInfo) => b.label + b.met)
        }.width('100%').margin({ top: 16 })
      }
    }.width('100%')
  }

  @Builder
  FeatureRow(label: string, detail: string, icon: string, action: () => void) {
    Row({ space: 10 }) {
      Image($rawfile('icons/' + icon + '.png')).width(26).height(26).objectFit(ImageFit.Contain)
      Column({ space: 3 }) {
        Text(label).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink).width('100%')
        if (detail.length > 0) { Text(detail).fontSize(12).fontColor(this.muted).width('100%') }
      }.layoutWeight(1)
      Text('›').fontSize(22).fontColor(this.muted)
    }.width('100%').constraintSize({ minHeight: 48 }).padding({ top: 10, bottom: 10 })
      .border({ width: { bottom: 1 }, color: '#d6c39d' }).onClick(action)
  }

  @Builder
  Profile() {
    Column({ space: 12 }) {
      Column({ space: 9 }) {
        Row({ space: 12 }) {
          this.ChosenPortrait(76)
          Column({ space: 5 }) {
            Text(this.book.nickname || '未命名记录员').fontSize(23).fontFamily(this.serif).fontColor(this.ink).width('100%')
            Text('Lv.' + this.level() + ' · ' + this.levelTitle()).fontSize(13).fontColor(this.green).width('100%')
          }.layoutWeight(1)
        }.width('100%')
        Text('下一等级 ' + this.xp() % 100 + ' / 100 XP').fontSize(12).fontColor(this.muted).width('100%')
        Progress({ value: this.xp() % 100, total: 100 }).color('#768b59').backgroundColor('#e5d7bb').width('100%')
      }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
      Row({ space: 10 }) {
        this.StatTile(this.book.diaries.length.toString(), '公开档案')
        this.StatTile(this.favoriteEntries().length.toString(), '重要回忆')
      }.width('100%')
      Column() {
        Text('星璃与生活').fontSize(22).fontFamily(this.serif).fontColor(this.ink).width('100%')
        this.FeatureRow('成就收藏', '记录生活获得的勋章', 'badges', () => { this.changeTab(2) })
        this.FeatureRow('专注时钟', '留一段安静时间', 'leaf', () => { this.openShelf(2) })
        this.FeatureRow('档案整理', '草稿、回收站与备份', 'save', () => { this.openShelf(4) })
        this.FeatureRow('星璃衣橱', '互动、换装与时节', 'me', () => { this.wardrobeFromProfile = true; this.view = 19 })
        this.FeatureRow('星璃陪伴', '来小屋坐一会儿', 'home', () => { this.openShelf(0) })
        this.FeatureRow('生活周报', '最近七天的回忆', 'books', () => { this.openShelf(3) })
        this.FeatureRow('时光信箱', '写给未来', 'records', () => { this.openShelf(1) })
      }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
      Column() {
        Text('档案馆设置').fontSize(22).fontFamily(this.serif).fontColor(this.ink).width('100%')
        this.FeatureRow('编辑资料', '', 'me', () => {
          this.nicknameText = this.book.nickname
          this.keeperText = this.book.keeper
          this.profileFromMe = true
          this.message = ''
          this.view = 5
        })
        this.FeatureRow('心情统计', '', 'leaf', () => { this.view = 10 })
        this.FeatureRow('手账偏好', '', 'gear', () => { this.openShelf(5) })
        this.FeatureRow('隐私与 PIN', '', 'gear', () => { this.view = 11 })
        this.FeatureRow('设置', '', 'gear', () => { this.view = 9 })
      }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
    }.width('100%')
  }

  @Builder
  StatTile(value: string, label: string) {
    Column({ space: 5 }) {
      Text(value).fontSize(26).fontFamily(this.serif).fontColor(this.green).width('100%')
      Text(label).fontSize(12).fontColor(this.muted).width('100%')
    }.layoutWeight(1).padding(12).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(10)
  }

  @Builder
  Stats() {
    Column() {

      Row({ space: 10 }) {
        this.StatTile(this.book.diaries.length.toString(), '公开记录')
        this.StatTile(this.favoriteEntries().length.toString(), '重要回忆')
      }.width('100%').margin({ bottom: 10 })
      Text('只统计未加锁的记录').fontSize(12).fontColor(this.muted).width('100%')
      ForEach(this.moods(), (word: string): void => {
        Row({ space: 8 }) {
          Text(word).fontSize(13).fontColor(this.ink)
          Progress({ value: this.moodCount(word), total: Math.max(1, this.book.diaries.length) })
            .color('#687a4c').layoutWeight(1)
          Text(this.moodCount(word).toString()).fontSize(13).fontColor(this.ink).fontWeight(FontWeight.Bold)
        }.width('100%').padding({ left: 13, right: 13, top: 12, bottom: 12 }).margin({ top: 8 })
          .backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(11)
      }, (word: string): string => word)
    }.width('100%')
  }

  @Builder
  Settings() {
    Column({ space: 12 }) {
      Column() {
        Text('日常设置').fontSize(22).fontFamily(this.serif).fontColor(this.ink).width('100%')
        this.FeatureRow('字号、纸色与提醒', '', 'gear', () => { this.openShelf(5) })
        this.FeatureRow('星璃 AI · 接口与记忆', '', 'books', () => { this.openAIChat() })
        this.FeatureRow('隐私与 PIN', '', 'gear', () => { this.view = 11 })
        this.FeatureRow('档案整理与备份', '', 'records', () => { this.openShelf(4) })
        this.FeatureRow('桌面服务卡片', '', 'home', () => { this.view = 20 })
      }.width('100%').padding(15).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
      this.Box('关于应用', '默认无需账号。AI 默认关闭，只有主动发送或测试才访问自行设置的 HTTPS 模型接口。')
      this.Box('数据与隐私', '普通日记保存在应用沙箱；加锁内容与图片使用系统密钥保护。AI 聊天与公开日记回信按发送前的说明处理；私密日记不会发送给 AI。删除应用可能导致本机资料及密钥消失。')
      this.Box('导出与删除', '在档案整理中可导出全部公开文字、处理草稿及回收站；聊天和已确认记忆可在星璃设置中清除。本机快照不等于跨设备备份。')
    }.width('100%')
  }

  @Builder
  CardPreview() {
    Column({ space: 12 }) {
      this.ChosenPortrait(76)
      Text('今日任务 ' + this.doneToday() + '/' + tasksForDay(this.book,this.today).length).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.ink)
      Progress({ value: this.doneToday(), total: Math.max(1,tasksForDay(this.book,this.today).length) }).color(this.green).width('100%')
      Button('快速记录').fbtn().width('100%').backgroundColor(this.green).fontColor('#fff9eb').onClick(() => { this.edit() })
      Text('原生桌面服务卡片：可从系统桌面添加，点击可快速打开手账。').fontSize(12).fontColor(this.muted).width('100%')
    }.width('100%').padding(16).backgroundColor('#fff9eb').border({ width: 1, color: '#d6c39d' }).borderRadius(13)
  }

  @Builder
  Privacy() {
    Column() {

      if (!this.vaultReady) {
        Text('系统加密不可用，私密档案功能已关闭。').fontSize(13).fontColor('#7a352f').width('100%')
      } else if (this.pinSet && !this.changingPin) {
        Text('私密档案 PIN 已设置').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
        Text('PIN 与私密内容由系统密钥加密保存在本机。在「时光手账」的私密存档中解锁查看；离开应用会自动重新锁定。')
          .fontSize(13).lineHeight(21).fontColor(this.muted).width('100%').margin({ top: 8 })
        if (this.message.length > 0) {
          Text(this.message).fontSize(13).fontColor(this.ink).width('100%').margin({ top: 8 })
        }
        Button('去解锁私密存档').fbtn().margin({ top: 12 })
          .onClick((): void => { this.closeView(); this.tab = 1 })
        Button('修改 PIN').fbtn().margin({ top: 10 }).onClick((): void => {
          this.clearPinInputs()
          this.message = ''
          this.changingPin = true
        })
      } else {
        if (this.changingPin) {
          Text('原 PIN').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
          TextInput({ placeholder: '原 PIN（6–12 位）', text: this.currentPin }).type(InputType.Password).maxLength(12).fInput()
            .margin({ top: 5, bottom: 10 }).onChange((value: string): void => { this.currentPin = value })
        }
        Text('新的 PIN（6–12 位数字）').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%')
        TextInput({ placeholder: '6 到 12 位数字', text: this.pinText }).type(InputType.Password).maxLength(12).fInput()
          .margin({ top: 5 }).onChange((value: string): void => { this.pinText = value })
        Text('再输入一次').fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.ink).width('100%').margin({ top: 11 })
        TextInput({ placeholder: '再输入 6–12 位数字', text: this.pinConfirm }).type(InputType.Password).maxLength(12).fInput()
          .margin({ top: 5 }).onChange((value: string): void => { this.pinConfirm = value })
        if (this.message.length > 0) {
          Text(this.message).fontSize(13).fontColor('#7a352f').width('100%').margin({ top: 8 })
        }
        Button('保存 PIN').fontSize(14).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(9).width('100%')
          .height(40).margin({ top: 12 }).enabled(!this.working)
          .onClick((): void => { this.savePin() })
      }
      Text('PIN 与私密内容由系统密钥加密保存，离开应用会重新锁定。').fontSize(12).fontColor(this.muted).width('100%')
        .margin({ top: 12 })
    }.width('100%')
  }

  @Builder
  Receipt() {
    Column() {

      Column({ space: 8 }) {
        Image($rawfile('icons/save.png')).width(56).height(56).objectFit(ImageFit.Contain)
        Text('今天，已被保存。').fontSize(28).fontFamily(this.serif).fontWeight(FontWeight.Bold).fontColor(this.ink)
        Text('「哼，又帮你保存了一份珍贵的回忆。」').fontSize(14).fontColor(this.ink)
        Text('新增档案 +20 XP').fontSize(14).fontColor(this.ink)
        Button('查看档案').fontSize(14).fontColor('#fff8e9').backgroundColor(this.green).borderRadius(10).width('100%').height(44).margin({ top: 4 })
          .onClick(() => { this.closeView(); this.tab = 1 })
        Button('回到小屋').fbtn().width('100%').height(44).onClick(() => { this.closeView(); this.tab = 0 })
      }.width('88%').padding({ left: 12, right: 12, top: 20, bottom: 20 }).margin({ top: 10 })
        .backgroundColor('#fbecd2').border({ width: 1, color: '#b99360' }).borderRadius(16)
        .alignItems(HorizontalAlign.Center).alignSelf(ItemAlign.Center)
    }.width('100%')
  }

  build() {
    if (!this.booted) {
      this.Splash()
    } else {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          if (this.view === 18) {
            Column() {
              Companion({diary:this.aiDiary,settings:this.aiSource===9,outfit:this.outfit,hasDraft:this.hasDraft,leave:()=>{this.back()},toDraft:(body: string)=>{this.openChatDraft(body)},offline:()=>{this.closeView();this.tab=0;this.view=7;this.dialogueIndex=0}})
            }.layoutWeight(1).width('100%')
          } else {
            if (this.view === 0 && this.tab === 0) { this.Mast() }
            else { this.Head(this.pageTitle(), this.view !== 0 || this.tab === 2 || this.badgeOpen >= 0) }
            Scroll(this.pageScroller) {
              Column() {
                if (!this.ready) {
                  if (this.message.length > 0) {
                    Text(this.message).fontSize(14).fontColor('#7a352f').width('100%')
                    Button('重试载入').fbtn().margin({ top: 10 }).onClick((): void => { this.load() })
                  } else {
                    Text('正在打开档案馆…').fontSize(14).fontColor(this.muted)
                  }
                } else if (this.view === 1) {
                  this.DraftPage()
                } else if (this.view === 2) {
                  this.Detail()
                } else if (this.view === 3) {

                  this.PinPanel()
                } else if (this.view === 4) {
                  this.Tasks()
                } else if (this.view === 5) {
                  this.ProfileInit()
                } else if (this.view === 6) {
                  this.Calendar()
                } else if (this.view === 7) {
                  this.Dialogue()
                } else if (this.view === 8) {
                  this.Intro()
                } else if (this.view === 9) {
                  this.Settings()
                } else if (this.view === 10) {
                  this.Stats()
                } else if (this.view === 11) {
                  this.Privacy()
                } else if (this.view === 12) {
                  this.Favorites()
                } else if (this.view === 13) {
                  this.Search()
                } else if (this.view === 14) {
                  this.TaskEdit()
                } else if (this.view === 15) {
                  this.Receipt()
                } else if (this.view === 16) {

                  this.PinPanel()
                } else if (this.view === 17) {
                  this.Shelf()
                } else if (this.view === 19) {
                  this.Wardrobe()
                } else if (this.view === 20) {
                  this.CardPreview()
                } else if (this.tab === 0) {
                  this.Home()
                } else if (this.tab === 1) {
                  this.Records()
                } else if (this.tab === 2) {
                  this.Collection()
                } else {
                  this.Profile()
                }
              }.width('100%').padding(this.view === 0 && this.tab === 0 ? { bottom: 9 } : { left: 16, right: 16, top: 16, bottom: 16 })
            }.layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
              .onAreaChange((_previous: Area, current: Area): void => {
                const width: number = typeof current.width === 'number' ? current.width :
                  typeof current.width === 'string' ? parseFloat(current.width) : 0
                if (Number.isFinite(width) && width > 0 && Math.abs(width - this.contentWidth) > 0.5) {
                  this.contentWidth = width
                }
              })

          }
          if (this.view === 1 && !this.discard && (!this.editPrivate || this.vaultOpen)) {
            Column() {
              Button(this.working ? '正在保存…' : '保存存档').fontSize(15).fontColor('#fff9eb')
                .backgroundColor(this.green).borderRadius(10).width('100%').height(44)
                .enabled(this.ready && !this.working && (!this.editPrivate || this.vaultOpen))
                .onClick(() => { this.saveDraft() })
            }.width('100%').padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .backgroundColor(this.paper).border({ width: { top: 1 }, color: '#d6c39d' })
          }
          if (this.view !== 1 && this.view !== 8 && (this.view !== 5 || this.profileFromMe)) {
            Row() {
              this.NavItem('小屋', 'home', 0)
              this.NavItem('档案', 'records', 1)
              this.NavItem(this.book.keeper, 'books', 4)
              this.NavItem('我的', 'me', 3)
            }.width('100%').height(58).backgroundColor('#f3e6ce').border({ width: { top: 1 }, color: '#e1bd8c' })
              .padding({ left: 2, right: 2, top: 3, bottom: 4 })
          }
        }.width('100%').height('100%')
          .backgroundColor(this.paperMode !== 0 ? this.papers[this.paperMode] : this.paper)

        if (this.message.length > 0 && !this.privacyAction && this.view !== 1 && this.view !== 3 && this.view !== 11 && this.view !== 15) {
          Text(this.message).fontSize(13).fontColor('#ffffff').backgroundColor('#3b4d39')
            .padding({ left: 14, right: 14, top: 9, bottom: 9 }).borderRadius(8).margin({ bottom: 76 })
            .constraintSize({ maxWidth: '88%' })
        }
      }.width('100%').height('100%')
    }
  }
}
