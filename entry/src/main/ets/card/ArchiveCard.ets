import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit'
import { Want, common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { Notebook, tasksForDay, localDate, streak } from '../model/Notebook'

function binding(p: preferences.Preferences): formBindingData.FormBindingData {
  const date = localDate(new Date())
  const current = date === p.getSync('day', '')
  return formBindingData.createFormBindingData({
    progressText: current ? p.getSync('progress','打开手账') : '新的一天',
    chain: current ? p.getSync('chain','') : '记录此刻',
    moodIndex: current ? p.getSync('face',0) : 0
  })
}

function update(p: preferences.Preferences, id: string): void {
  formProvider.updateForm(id,binding(p)).catch(() => {})
}

export function updateDesk(context: common.Context, book: Notebook, face: number): void {
  try {
    const p = preferences.getPreferencesSync(context, { name: 'archive_desk' })
    const day = localDate(new Date())
    const tasks = tasksForDay(book,day)
    p.putSync('day',day)
    p.putSync('progress', '任务 ' + tasks.filter(t => t.doneOn === day).length + ' / ' + tasks.length)
    p.putSync('chain', '连续记录 ' + streak(book,day) + ' 天')
    p.putSync('face', Math.max(0,face))
    p.flush().then(() => {
      const ids = p.getSync('ids', []) as string[]
      ids.forEach((id: string) => { update(p,id) })
    }).catch(() => {})
  } catch (_) {}
}

export default class ArchiveCard extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const p = preferences.getPreferencesSync(this.context, { name: 'archive_desk' })
    const id = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] || '')
    const ids = p.getSync('ids', []) as string[]
    if (id && !ids.includes(id)) {
      p.putSync('ids', ids.concat([id]))
      p.flushSync()
    }
    return binding(p)
  }
  onUpdateForm(id: string): void {
    update(preferences.getPreferencesSync(this.context, { name: 'archive_desk' }),id)
  }
  onRemoveForm(id: string): void {
    const p = preferences.getPreferencesSync(this.context, { name: 'archive_desk' })
    p.putSync('ids',(p.getSync('ids',[]) as string[]).filter((v: string) => v !== id))
    p.flushSync()
  }
}