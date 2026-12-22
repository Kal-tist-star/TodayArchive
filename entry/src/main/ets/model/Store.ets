import { preferences } from '@kit.ArkData'
import { common } from '@kit.AbilityKit'
import { decodeBook, Notebook } from './Notebook'

export class ArchiveStore {
  private db: preferences.Preferences
  private readonly BOOK: string = 'notebook.v1'

  private constructor(db: preferences.Preferences) {
    this.db = db
  }

  static async open(context: common.Context): Promise<ArchiveStore> {
    const db: preferences.Preferences = await preferences.getPreferences(context, { name: 'today_archive' })
    return new ArchiveStore(db)
  }

  async read(): Promise<Notebook> {
    const raw: preferences.ValueType = await this.db.get(this.BOOK, '')
    if (typeof raw !== 'string') {
      throw new Error('存储格式不正确')
    }
    return decodeBook(raw)
  }

  async write(book: Notebook, canCommit?: () => boolean): Promise<void> {
    const old: preferences.ValueType = await this.db.get(this.BOOK, '')
    try {
      if (canCommit && !canCommit()) {
        throw new Error('操作已取消。')
      }
      await this.db.put(this.BOOK, JSON.stringify(book))
      if (canCommit && !canCommit()) {
        throw new Error('操作已取消。')
      }
      await this.db.flush()
    } catch (_error) {
      // Avoid leaving an uncommitted write in the preferences instance's cache.
      try {
        await this.db.put(this.BOOK, old)
        await this.db.flush()
      } catch (_restoreError) {
        throw new Error('存储发生错误，恢复旧值也失败。请退出后检查已有档案。')
      }
      throw new Error('没有保存到本地。请重试。')
    }
  }
}
