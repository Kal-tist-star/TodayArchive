import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'

// Preferences is for settings, not ever-growing journal payloads. A separate
// bounded sandbox file preserves the existing payload and its encryption format.
const HEADER: string = 'TODAYARCHIVE_PAYLOAD_V1\n'
const MAX_BYTES: number = 16 * 1024 * 1024

export class FilePayloadStore {
  private path: string
  private marker: string
  private busy: boolean = false
  private db: preferences.Preferences
  private legacyKey: string
  private validator: (raw: string) => void

  private constructor(context: common.Context, db: preferences.Preferences, legacyKey: string,
    slot: string, validator: (raw: string) => void) {
    if (!context.filesDir || !/^[a-z0-9_-]{1,40}$/.test(slot)) {
      throw new Error('应用沙箱或存储位置不可用。')
    }
    this.path = context.filesDir + '/todayarchive_payload_' + slot + '.dat'
    this.marker = 'file_payload_v1_' + slot
    this.db = db
    this.legacyKey = legacyKey
    this.validator = validator
  }

  static async open(context: common.Context, db: preferences.Preferences, legacyKey: string,
    slot: string, validator: (raw: string) => void): Promise<FilePayloadStore> {
    const store = new FilePayloadStore(context, db, legacyKey, slot, validator)
    if (await fileIo.access(store.path)) {
      // The new file is authoritative. Never fall back to an old, possibly
      // private-turned-public value, or to an empty journal after corruption.
      await store.read()
    } else {
      if (db.getSync(store.marker, false) === true) {
        throw new Error('已迁移的本机文件缺失，请保留原数据并检查备份。')
      }
      const raw = db.getSync(legacyKey, '')
      if (typeof raw !== 'string') {
        throw new Error('旧版存储格式异常，未迁移。')
      }
      validator(raw)
      await store.write(raw)
      if (await store.read() !== raw) {
        throw new Error('本机迁移校验失败，旧数据仍然保留。')
      }
    }
    // Only remove the legacy copy after validating the durable file. Retry
    // interrupted cleanup on reopen. A stale plaintext journal must not remain
    // in preferences when a user later moves an entry to the private vault.
    db.putSync(store.marker, true)
    if (db.hasSync(legacyKey)) {
      db.deleteSync(legacyKey)
    }
    await db.flush()
    return store
  }

  async read(): Promise<string> {
    const file = await fileIo.open(this.path, fileIo.OpenMode.READ_ONLY)
    try {
      const stat = await fileIo.stat(file.fd)
      if (!Number.isSafeInteger(stat.size) || stat.size < HEADER.length || stat.size > MAX_BYTES) {
        throw new Error('本机存档长度异常，未覆盖。')
      }
      const buffer = new ArrayBuffer(stat.size)
      if (await fileIo.read(file.fd, buffer) !== stat.size) {
        throw new Error('本机存档读取不完整，未覆盖。')
      }
      const bytes = new Uint8Array(buffer)
      try {
        const data = util.TextDecoder.create('utf-8').decodeWithStream(bytes)
        if (!data.startsWith(HEADER)) { throw new Error('本机存档格式异常，未覆盖。') }
        const raw = data.slice(HEADER.length)
        this.validator(raw)
        return raw
      } finally { bytes.fill(0) }
    } finally { await fileIo.close(file) }
  }

  async write(raw: string, canCommit?: () => boolean): Promise<void> {
    if (this.busy) { throw new Error('本机存档正在保存，请稍后重试。') }
    this.validator(raw)
    if (canCommit && !canCommit()) { throw new Error('操作已取消。') }
    this.busy = true
    const tmp = this.path + '.tmp'
    let committed = false
    let bytes: Uint8Array | undefined
    try {
      bytes = util.TextEncoder.create('utf-8').encodeInto(HEADER + raw)
      if (bytes.length > MAX_BYTES) { throw new Error('本机存档已达到容量上限。') }
      const buffer = new ArrayBuffer(bytes.length)
      new Uint8Array(buffer).set(bytes)
      try {
        const file = await fileIo.open(tmp, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
        try {
          if (await fileIo.write(file.fd, buffer) !== bytes.length) {
            throw new Error('本机存档未能完整落盘。')
          }
          await fileIo.fsync(file.fd)
        } finally { await fileIo.close(file) }
      } finally { new Uint8Array(buffer).fill(0) }
      if (canCommit && !canCommit()) { throw new Error('操作已取消。') }
      // Same directory, synchronous final rename: no await between the privacy
      // generation check and the replacement. Never unlink the live file first.
      fileIo.renameSync(tmp, this.path)
      committed = true
    } finally {
      if (bytes) { bytes.fill(0) }
      if (!committed) {
        try { if (await fileIo.access(tmp)) { await fileIo.unlink(tmp) } } catch (_cleanup) {}
      }
      this.busy = false
    }
  }
}
