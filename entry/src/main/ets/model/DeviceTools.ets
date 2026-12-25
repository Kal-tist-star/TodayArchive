import { common } from '@kit.AbilityKit'
import { reminderAgentManager as agent } from '@kit.BackgroundTasksKit'
import { notificationManager } from '@kit.NotificationKit'
import { picker, fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { Diary, Notebook, localDate, tasksForDay } from './Notebook'
import { publicArchiveMarkdown } from './PublicExport'

async function exportText(context: common.UIAbilityContext, name: string, body: string): Promise<boolean> {
  const dialog = new picker.DocumentViewPicker(context)
  const result = await dialog.save({ newFileNames: [name] })
  if (!result.length) { return false }
  const bytes = util.TextEncoder.create().encodeInto(body)
  const file = await fileIo.open(result[0], fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
  try {
    const buffer = new ArrayBuffer(bytes.length)
    new Uint8Array(buffer).set(bytes)
    if (await fileIo.write(file.fd, buffer) !== bytes.length) { throw new Error('导出未完成。') }
    await fileIo.fsync(file.fd)
  } finally {
    await fileIo.close(file)
  }
  return true
}

export async function exportPage(context: common.UIAbilityContext, d: Diary): Promise<boolean> {
  const body: string = '# ' + d.title + '\n\n' + d.date + ' ' + d.time + '  ·  ' + d.mood + '  ·  ' +
    d.weather + '\n\n' + d.body + '\n\n' + d.tags + '\n'
  return exportText(context, '手账-' + d.date + '.md', body)
}

export async function exportPublicArchive(context: common.UIAbilityContext, book: Notebook): Promise<boolean> {
  if (!book.diaries.length) { return false }
  return exportText(context, '今日已存档-公开记录-' + localDate(new Date()) + '.md', publicArchiveMarkdown(book))
}

export async function reminders(context: common.UIAbilityContext, enabled: boolean, time: string, book: Notebook): Promise<void> {
  if (!enabled) { await agent.cancelAllReminders(); return }
  if (!await notificationManager.isNotificationEnabled()) { await notificationManager.requestEnableNotification(context) }
  if (!await notificationManager.isNotificationEnabled()) { throw new Error('请先允许通知。') }
  const hour: number = Number(time.slice(0,2))
  const minute: number = Number(time.slice(3))
  const day = localDate(new Date())
  const pending: boolean = tasksForDay(book, day).some((t) => t.doneOn !== day)
  const alarm: agent.ReminderRequestAlarm = {
    reminderType: agent.ReminderType.REMINDER_TYPE_ALARM,
    title: '今日已存档', content: '写下今天的一件小事吧。', hour: hour, minute: minute,
    daysOfWeek: [1,2,3,4,5,6,7], notificationId: 101, ringDuration: 0, tapDismissed: true,
    wantAgent: { pkgName: context.applicationInfo.name, abilityName: 'EntryAbility' }
  }
  await agent.cancelAllReminders()
  try {
    await agent.publishReminder(alarm)
    const dates: string[] = Array.from(new Set<string>(book.letters.filter((l) => l.due > day).map((l) => l.due))).sort()
    if (pending && new Date(day + 'T' + time + ':00').getTime() > Date.now()) { dates.unshift(day) }
    for (let j: number = 0; j < Math.min(8, dates.length); j++) {
      const date = dates[j].split('-')
      const calendar: agent.ReminderRequestCalendar = {
        reminderType: agent.ReminderType.REMINDER_TYPE_CALENDAR,
        title: '今日已存档', content: dates[j] === day ? '还有任务等你查看。' : '时光信箱有信可以拆封了。',
        notificationId: 102 + j, ringDuration: 0, tapDismissed: true,
        dateTime: { year: Number(date[0]), month: Number(date[1]), day: Number(date[2]), hour: hour, minute: minute, second: 0 },
        wantAgent: { pkgName: context.applicationInfo.name, abilityName: 'EntryAbility' }
      }
      await agent.publishReminder(calendar)
    }
  } catch (err) {
    await agent.cancelAllReminders()
    throw new Error('系统未接受提醒，请检查权限和设备支持。')
  }
}
