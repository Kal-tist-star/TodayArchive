import { preferences } from '@kit.ArkData'
import { common } from '@kit.AbilityKit'
import { decodeBook, Notebook } from './Notebook'
import { FilePayloadStore } from './FilePayloadStore'

export class ArchiveStore {
  private payload: FilePayloadStore

  private constructor(payload: FilePayloadStore) {
    this.payload = payload
  }

  static async open(context: common.Context): Promise<ArchiveStore> {
    const db: preferences.Preferences = await preferences.getPreferences(context, { name: 'today_archive' })
    const payload = await FilePayloadStore.open(context, db, 'notebook.v1', 'notebook',
      (raw: string): void => { decodeBook(raw) })
    return new ArchiveStore(payload)
  }

  async read(): Promise<Notebook> {
    return decodeBook(await this.payload.read())
  }

  async write(book: Notebook, canCommit?: () => boolean): Promise<void> {
    await this.payload.write(JSON.stringify(book), canCommit)
  }
}
