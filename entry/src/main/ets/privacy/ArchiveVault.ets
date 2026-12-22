import { common } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { preferences } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { fileIo } from '@kit.CoreFileKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { huks } from '@kit.UniversalKeystoreKit'

// Device HUKS AES-256 key wraps a fresh random AES-256 key for each object.
// PIN is only an in-app access gate; it is never a data-encryption key.
const KEY_ALIAS: string = 'today-archive.vault.wrapping.1'
const PREFS_NAME: string = 'today_archive_vault_1'
const PIN_SLOT: string = 'sealed_pin_verifier'
const KEY_SLOT: string = 'device_key_initialized'
const FAIL_SLOT: string = 'pin_failures'
const UNTIL_SLOT: string = 'pin_cooldown_until'
const PIN_AAD: string = 'today-archive/v1/pin'
const SESS_MS: number = 2 * 60 * 1000
const FAIL_MS: number = 60 * 1000
const MAX_TEXT: number = 16384
export const ARCHIVE_MAX_IMAGE: number = 3 * 1024 * 1024
const HEADER: number = 89 // version, wrapping nonce(12), wrapped key+tag(48), nonce(12), tag(16)

function utf8(s: string): Uint8Array {
  return util.TextEncoder.create('utf-8').encodeInto(s)
}

function asText(b: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeWithStream(b)
}

function randomBytes(n: number): Uint8Array {
  return cryptoFramework.createRandom().generateRandomSync(n).data
}

function validId(id: string): void {
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(id)) {
    throw new Error('无效的档案编号。')
  }
}

function equals(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) {
    return false
  }
  let result: number = 0
  for (let i: number = 0; i < a.length; i++) {
    result |= a[i] ^ b[i]
  }
  return result === 0
}

function validPin(pin: string): boolean {
  return /^[0-9]{6,12}$/.test(pin)
}

async function pinHash(pin: string, salt: Uint8Array): Promise<Uint8Array> {
  const pwd: Uint8Array = utf8(pin)
  try {
    const args: cryptoFramework.PBKDF2Spec = {
      algName: 'PBKDF2', password: pwd, salt: salt, iterations: 210000, keySize: 32
    }
    const result: cryptoFramework.DataBlob = await cryptoFramework.createKdf('PBKDF2|SHA256').generateSecret(args)
    if (result.data.length !== 32) {
      throw new Error('无法获取 PIN 校验数据。')
    }
    return result.data
  } finally {
    pwd.fill(0)
  }
}

function gcmParams(nonce: Uint8Array, aad: string, tag: Uint8Array): cryptoFramework.GcmParamsSpec {
  const params: cryptoFramework.GcmParamsSpec = {
    algName: 'GcmParamsSpec', iv: { data: nonce }, aad: { data: utf8(aad) }, authTag: { data: tag }
  }
  return params
}

function keyOptions(): huks.HuksOptions {
  const options: huks.HuksOptions = { properties: [] }
  return options
}

function keyGenerationOptions(): huks.HuksOptions {
  const options: huks.HuksOptions = {
    properties: [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT }
    ]
  }
  return options
}

async function transformKey(nonce: Uint8Array, aad: string, input: Uint8Array,
  encrypt: boolean, tag: Uint8Array): Promise<Uint8Array> {
  const params: huks.HuksParam[] = [
    { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
    { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
    { tag: huks.HuksTag.HUKS_TAG_PURPOSE,
      value: encrypt ? huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT : huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
    { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
    { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
    { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
    { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: utf8(aad + '/key') }
  ]
  if (!encrypt) {
    params.push({ tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag })
  }
  const start: huks.HuksOptions = { properties: params }
  const finish: huks.HuksOptions = { properties: params, inData: input }
  const active: huks.HuksSessionHandle = await huks.initSession(KEY_ALIAS, start)
  let result: huks.HuksReturnResult
  try {
    result = await huks.finishSession(active.handle, finish)
  } catch (err) {
    try {
      await huks.abortSession(active.handle, keyOptions())
    } catch (_) {
      // Failure may already have closed the handle; never mask the original error.
    }
    throw new Error('设备密钥无法处理这个档案。')
  }
  const output: Uint8Array | undefined = result.outData
  if (output === undefined) {
    throw new Error('设备密钥没有返回有效结果。')
  }
  if (!encrypt && output.length === 32) {
    return output
  }
  if (encrypt && output.length === 48) {
    // Standard OpenHarmony result: ciphertext followed by 16-byte tag.
    return output
  }
  if (encrypt && output.length === 32 && result.properties !== undefined) {
    // Some provider implementations expose the tag separately.
    for (let i: number = 0; i < result.properties.length; i++) {
      const p: huks.HuksParam = result.properties[i]
      const v: boolean | number | bigint | Uint8Array = p.value
      if (p.tag === huks.HuksTag.HUKS_TAG_AE_TAG && v instanceof Uint8Array && v.length === 16) {
        const packed: Uint8Array = new Uint8Array(48)
        packed.set(output, 0)
        packed.set(v, 32)
        return packed
      }
    }
  }
  if (!encrypt) {
    output.fill(0)
  }
  throw new Error('无法识别设备密钥的认证结果。')
}

async function encryptPayload(aad: string, plain: Uint8Array): Promise<Uint8Array> {
  const wrapperNonce: Uint8Array = randomBytes(12)
  const payloadNonce: Uint8Array = randomBytes(12)
  const raw: Uint8Array = randomBytes(32)
  const rawBlob: cryptoFramework.DataBlob = { data: raw }
  try {
    const wrap: Uint8Array = await transformKey(wrapperNonce, aad, raw, true, new Uint8Array(0))
    const secret: cryptoFramework.SymKey = await cryptoFramework.createSymKeyGenerator('AES256').convertKey(rawBlob)
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding')
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, secret,
      gcmParams(payloadNonce, aad, new Uint8Array(16)))
    const body: cryptoFramework.DataBlob = await cipher.update({ data: plain })
    const auth: cryptoFramework.DataBlob = await cipher.doFinal(null)
    if (!auth || auth.data.length !== 16 || !body || body.data.length !== plain.length) {
      throw new Error('加密未返回有效的认证数据。')
    }
    const packet: Uint8Array = new Uint8Array(HEADER + body.data.length)
    packet[0] = 1
    packet.set(wrapperNonce, 1)
    packet.set(wrap, 13)
    packet.set(payloadNonce, 61)
    packet.set(auth.data, 73)
    packet.set(body.data, HEADER)
    return packet
  } finally {
    raw.fill(0)
  }
}

async function decryptPayload(aad: string, packet: Uint8Array, max: number): Promise<Uint8Array> {
  if (packet.length <= HEADER || packet.length > HEADER + max || packet[0] !== 1) {
    throw new Error('加密档案格式或版本无效。')
  }
  const raw: Uint8Array = await transformKey(packet.slice(1, 13), aad, packet.slice(13, 45), false,
    packet.slice(45, 61))
  let plain: cryptoFramework.DataBlob | undefined
  try {
    const rawBlob: cryptoFramework.DataBlob = { data: raw }
    const key: cryptoFramework.SymKey = await cryptoFramework.createSymKeyGenerator('AES256').convertKey(rawBlob)
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding')
    await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, key,
      gcmParams(packet.slice(61, 73), aad, packet.slice(73, HEADER)))
    plain = await cipher.update({ data: packet.slice(HEADER) })
    await cipher.doFinal(null)  // GCM authenticates here; never expose update output earlier.
    if (!plain || plain.data.length !== packet.length - HEADER) {
      throw new Error('档案认证失败。')
    }
    return plain.data
  } catch (_) {
    if (plain) {
      plain.data.fill(0)
    }
    throw new Error('档案无法认证，未显示任何内容。')
  } finally {
    raw.fill(0)
  }
}

function supportedImage(b: Uint8Array): boolean {
  if (b.length < 12 || b.length > ARCHIVE_MAX_IMAGE) {
    return false
  }
  const jpeg: boolean = b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff
  const png: boolean = b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47 &&
    b[4] === 13 && b[5] === 10 && b[6] === 26 && b[7] === 10
  const webp: boolean = b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 &&
    b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50
  return jpeg || png || webp
}

async function readBounded(path: string, max: number): Promise<Uint8Array> {
  const file: fileIo.File = await fileIo.open(path, fileIo.OpenMode.READ_ONLY)
  try {
    const stat: fileIo.Stat = await fileIo.stat(file.fd)
    if (!Number.isSafeInteger(stat.size) || stat.size <= 0 || stat.size > max) {
      throw new Error('图片或附件大小无效。图片最大 3 MB。')
    }
    const buf: ArrayBuffer = new ArrayBuffer(stat.size)
    const size: number = await fileIo.read(file.fd, buf)
    if (size !== stat.size) {
      new Uint8Array(buf).fill(0)
      throw new Error('文件不完整，请重新选择图片。')
    }
    return new Uint8Array(buf)
  } finally {
    await fileIo.close(file)
  }
}

export class ArchiveVault {
  private prefs: preferences.Preferences | undefined
  private filesPath: string = ''
  private initialized: boolean = false
  private initializePending: Promise<void> | undefined
  private keyPending: Promise<void> | undefined
  private keyReady: boolean = false
  private authBusy: boolean = false
  private pinExists: boolean = false
  private openUntil: number = 0
  private epoch: number = 0
  private imageWrites: Set<string> = new Set<string>()

  async initialize(context: common.Context): Promise<void> {
    if (this.initialized) {
      return
    }
    if (this.initializePending === undefined) {
      this.initializePending = this.load(context)
    }
    try {
      await this.initializePending
    } finally {
      this.initializePending = undefined
    }
  }

  private async load(context: common.Context): Promise<void> {
    const prefsStore: preferences.Preferences = await preferences.getPreferences(context, { name: PREFS_NAME })
    const hasPin: boolean = await prefsStore.has(PIN_SLOT)
    if (hasPin) {
      const verifier: preferences.ValueType = await prefsStore.get(PIN_SLOT, '')
      if (typeof verifier !== 'string' || verifier.length === 0) {
        throw new Error('PIN 数据损坏，不会覆盖原数据。')
      }
    }
    if (context.filesDir.length === 0) {
      throw new Error('应用沙箱不可用。')
    }
    this.prefs = prefsStore
    this.filesPath = context.filesDir
    this.pinExists = hasPin
    this.initialized = true
    this.lock()
  }

  private store(): preferences.Preferences {
    const existing: preferences.Preferences | undefined = this.prefs
    if (existing === undefined || !this.initialized) {
      throw new Error('档案金库尚未准备好。')
    }
    return existing
  }

  private async prepareKey(): Promise<void> {
    if (this.keyReady) {
      return
    }
    if (this.keyPending === undefined) {
      this.keyPending = this.ensureKey()
    }
    try {
      await this.keyPending
    } finally {
      this.keyPending = undefined
    }
  }

  private async ensureKey(): Promise<void> {
    const p: preferences.Preferences = this.store()
    let exists: boolean = false
    try {
      exists = await huks.isKeyItemExist(KEY_ALIAS, keyOptions())
    } catch (err) {
      const failure: BusinessError = err as BusinessError
      if (failure === undefined || failure.code !== 12000011) {
        throw new Error('查询设备密钥状态失败，请稍后再试。')
      }
    }
    const marker: preferences.ValueType = await p.get(KEY_SLOT, false)
    if (!exists) {
      if (marker !== false || this.pinExists) {
        throw new Error('此设备的档案密钥不可用，不会生成新密钥覆盖原档案。')
      }
      await huks.generateKeyItem(KEY_ALIAS, keyGenerationOptions())
    }
    if (marker !== true) {
      await p.put(KEY_SLOT, true)
      await p.flush()
    }
    this.keyReady = true
  }

  hasPin(): boolean {
    return this.pinExists
  }

  remainingSessionMs(): number {
    return Math.max(0, this.openUntil - Date.now())
  }

  isUnlocked(): boolean {
    return this.pinExists && this.openUntil > Date.now()
  }

  lock(): void {
    this.epoch += 1
    this.openUntil = 0
  }

  private requireOpen(): number {
    if (!this.isUnlocked()) {
      throw new Error('请先解锁私密档案。')
    }
    return this.epoch
  }

  private confirmOpen(epoch: number): void {
    if (epoch !== this.epoch || !this.isUnlocked()) {
      throw new Error('私密档案已锁定，请重新解锁。')
    }
  }

  async configurePin(pin: string): Promise<void> {
    const p: preferences.Preferences = this.store()
    if (this.pinExists || this.authBusy) {
      throw new Error('PIN 已配置或正在处理，不支持覆盖。')
    }
    if (!validPin(pin)) {
      throw new Error('隐私 PIN 需要 6 至 12 位数字。')
    }
    this.authBusy = true
    const epoch: number = this.epoch
    try {
      const encoded: string = await this.encodePin(pin)
      await p.put(FAIL_SLOT, 0)
      await p.put(UNTIL_SLOT, 0)
      await p.put(PIN_SLOT, encoded)
      try {
        await p.flush()
      } catch (_) {
        // A flush can fail after updating the in-memory preference. Disallow
        // a second configure request until a restart confirms persisted state.
        this.pinExists = true
        this.lock()
        throw new Error('PIN 落盘失败。请重启确认，不要输入真实隐私内容。')
      }
      this.pinExists = true
      if (epoch === this.epoch) {
        this.openUntil = Date.now() + SESS_MS
      }
    } finally {
      this.authBusy = false
    }
  }

  private async encodePin(pin: string): Promise<string> {
    const proof: Uint8Array = new Uint8Array(48)
    try {
      await this.prepareKey()
      const salt: Uint8Array = randomBytes(16)
      proof.set(salt, 0)
      const digest: Uint8Array = await pinHash(pin, salt)
      try {
        proof.set(digest, 16)
      } finally {
        digest.fill(0)
      }
      return new util.Base64Helper().encodeToStringSync(await encryptPayload(PIN_AAD, proof))
    } finally {
      proof.fill(0)
    }
  }

  async changePin(current: string, replacement: string): Promise<boolean> {
    if (!validPin(replacement) || replacement === current) {
      throw new Error('请使用不同的 6 至 12 位数字 PIN。')
    }
    if (!await this.unlock(current)) {
      return false
    }
    const epoch: number = this.requireOpen()
    const p: preferences.Preferences = this.store()
    this.authBusy = true
    try {
      const previous: preferences.ValueType = await p.get(PIN_SLOT, '')
      if (typeof previous !== 'string' || !previous) {
        throw new Error('原 PIN 校验数据不可用。')
      }
      const encoded: string = await this.encodePin(replacement)
      this.confirmOpen(epoch)
      try {
        await p.put(PIN_SLOT, encoded)
        this.confirmOpen(epoch)
        await p.flush()
      } catch (_writeError) {
        try {
          await p.put(PIN_SLOT, previous)
          await p.flush()
        } catch (_restoreError) {
          throw new Error('PIN 恢复失败，请重启确认。')
        }
        throw new Error('修改失败，原 PIN 已恢复。')
      }
      return true
    } finally {
      this.lock()
      this.authBusy = false
    }
  }

  async unlock(pin: string): Promise<boolean> {
    const p: preferences.Preferences = this.store()
    if (!this.pinExists || this.authBusy) {
      return false
    }
    this.authBusy = true
    this.lock()
    const epoch: number = this.epoch
    let proof: Uint8Array | undefined
    let digest: Uint8Array | undefined
    try {
      const storedUntil: preferences.ValueType = await p.get(UNTIL_SLOT, 0)
      if (typeof storedUntil !== 'number' || !Number.isSafeInteger(storedUntil) || storedUntil < 0) {
        throw new Error('PIN 状态无效。')
      }
      if (storedUntil > Date.now()) {
        throw new Error('尝试次数过多，请稍后再解锁。')
      }
      if (!validPin(pin)) {
        return false
      }
      await this.prepareKey()
      const stored: preferences.ValueType = await p.get(PIN_SLOT, '')
      if (typeof stored !== 'string' || stored.length === 0 || stored.length > 256) {
        throw new Error('PIN 校验数据无效。')
      }
      proof = await decryptPayload(PIN_AAD, new util.Base64Helper().decodeSync(stored), 48)
      if (proof.length !== 48) {
        throw new Error('PIN 校验数据不完整。')
      }
      digest = await pinHash(pin, proof.slice(0, 16))
      const verified: boolean = equals(proof.subarray(16), digest)
      if (!verified) {
        const storedFails: preferences.ValueType = await p.get(FAIL_SLOT, 0)
        const fails: number = (typeof storedFails === 'number' && storedFails >= 0 ? storedFails : 0) + 1
        await p.put(FAIL_SLOT, fails >= 5 ? 0 : fails)
        if (fails >= 5) {
          await p.put(UNTIL_SLOT, Date.now() + FAIL_MS)
        }
        await p.flush()
        return false
      }
      await p.put(FAIL_SLOT, 0)
      await p.put(UNTIL_SLOT, 0)
      await p.flush()
      if (epoch !== this.epoch) {
        return false
      }
      this.openUntil = Date.now() + SESS_MS
      return true
    } finally {
      if (proof) {
        proof.fill(0)
      }
      if (digest) {
        digest.fill(0)
      }
      this.authBusy = false
    }
  }

  async sealText(id: string, text: string): Promise<string> {
    validId(id)
    const epoch: number = this.requireOpen()
    const plain: Uint8Array = utf8(text)
    try {
      if (plain.length === 0 || plain.length > MAX_TEXT) {
        throw new Error('私密档案的文字需要在 1 至 16384 字节之内。')
      }
      await this.prepareKey()
      const result: Uint8Array = await encryptPayload('today-archive/v1/entry/' + id, plain)
      this.confirmOpen(epoch)
      return new util.Base64Helper().encodeToStringSync(result)
    } finally {
      plain.fill(0)
    }
  }

  async openText(id: string, envelope: string): Promise<string> {
    validId(id)
    const epoch: number = this.requireOpen()
    if (envelope.length === 0 || envelope.length > Math.ceil((MAX_TEXT + HEADER) / 3) * 4) {
      throw new Error('私密档案编码长度无效。')
    }
    await this.prepareKey()
    const bytes: Uint8Array = await decryptPayload('today-archive/v1/entry/' + id,
      new util.Base64Helper().decodeSync(envelope), MAX_TEXT)
    try {
      this.confirmOpen(epoch)
      return asText(bytes)
    } finally {
      bytes.fill(0)
    }
  }

  async wrapLocal(slot: string, text: string): Promise<string> {
    await this.prepareKey()
    const bytes: Uint8Array = utf8(text)
    try {
      if (bytes.length > 8 * 1024 * 1024) { throw new Error('快照超出本机容量。') }
      return new util.Base64Helper().encodeToStringSync(await encryptPayload('local-v2/' + slot, bytes))
    } finally {
      bytes.fill(0)
    }
  }

  async unwrapLocal(slot: string, encoded: string): Promise<string> {
    const epoch: number = this.epoch
    if (this.pinExists) { this.requireOpen() }
    await this.prepareKey()
    const bytes: Uint8Array = await decryptPayload('local-v2/' + slot,
      new util.Base64Helper().decodeSync(encoded), 8 * 1024 * 1024)
    try {
      if (this.pinExists) { this.confirmOpen(epoch) }
      return asText(bytes)
    } finally {
      bytes.fill(0)
    }
  }

  private imagePath(id: string, privateImage: boolean): string {
    this.store()
    validId(id)
    return this.filesPath + '/today_archive_' + (privateImage ? 'priv_' : 'pub_') + id + '.enc'
  }

  private imageAad(id: string, privateImage: boolean): string {
    return 'today-archive/v1/photo/' + (privateImage ? 'private/' : 'public/') + id
  }

  async pickImage(): Promise<Uint8Array | undefined> {
    this.store()
    const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
    options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
    options.maxSelectNumber = 1
    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker()
    const result: photoAccessHelper.PhotoSelectResult = await picker.select(options)
    if (result.photoUris.length === 0) {
      return undefined
    }
    const bytes: Uint8Array = await readBounded(result.photoUris[0], ARCHIVE_MAX_IMAGE)
    if (!supportedImage(bytes)) {
      bytes.fill(0)
      throw new Error('请选择 3 MB 以内的 JPEG、PNG 或 WebP 图片。')
    }
    return bytes
  }

  async storeImage(id: string, bytes: Uint8Array, privateImage: boolean = true): Promise<void> {
    const path: string = this.imagePath(id, privateImage)
    const epoch: number = privateImage ? this.requireOpen() : 0
    if (!supportedImage(bytes)) {
      throw new Error('请选择 3 MB 以内的 JPEG、PNG 或 WebP 图片。')
    }
    if (this.imageWrites.has(path)) {
      throw new Error('附件正在保存。')
    }
    this.imageWrites.add(path)
    const tmpToken: Uint8Array = randomBytes(12)
    const tmpPath: string = path + '.' + Array.from(tmpToken).map((n: number): string =>
      n.toString(16).padStart(2, '0')).join('') + '.tmp'
    let done: boolean = false
    try {
      if (await fileIo.access(path)) {
        throw new Error('图片编号已使用，请创建新的附件编号。')
      }
      await this.prepareKey()
      const encrypted: Uint8Array = await encryptPayload(this.imageAad(id, privateImage), bytes)
      if (privateImage) {
        this.confirmOpen(epoch)
      }
      const file: fileIo.File = await fileIo.open(tmpPath, fileIo.OpenMode.WRITE_ONLY |
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
      try {
        const encoded: ArrayBuffer = new ArrayBuffer(encrypted.length)
        new Uint8Array(encoded).set(encrypted)
        const n: number = await fileIo.write(file.fd, encoded)
        if (n !== encrypted.length) {
          throw new Error('加密附件未能完整落盘。')
        }
        await fileIo.fsync(file.fd)
      } finally {
        await fileIo.close(file)
      }
      if (privateImage) {
        this.confirmOpen(epoch)
      }
      await fileIo.rename(tmpPath, path)
      done = true
    } finally {
      this.imageWrites.delete(path)
      if (!done) {
        try {
          if (await fileIo.access(tmpPath)) {
            await fileIo.unlink(tmpPath)
          }
        } catch (_) {
          // Temporary files contain authenticated ciphertext only.
        }
      }
    }
  }

  async pickAndStoreImage(id: string, privateImage: boolean = true): Promise<boolean> {
    const bytes: Uint8Array | undefined = await this.pickImage()
    if (bytes === undefined) {
      return false
    }
    try {
      await this.storeImage(id, bytes, privateImage)
      return true
    } finally {
      bytes.fill(0)
    }
  }

  async readImage(id: string, privateImage: boolean = true): Promise<Uint8Array> {
    const path: string = this.imagePath(id, privateImage)
    const epoch: number = privateImage ? this.requireOpen() : 0
    await this.prepareKey()
    const encrypted: Uint8Array = await readBounded(path, ARCHIVE_MAX_IMAGE + HEADER)
    const bytes: Uint8Array = await decryptPayload(this.imageAad(id, privateImage), encrypted, ARCHIVE_MAX_IMAGE)
    try {
      if (privateImage) {
        this.confirmOpen(epoch)
      }
      if (!supportedImage(bytes)) {
        throw new Error('附件格式无效。')
      }
      return bytes
    } catch (err) {
      bytes.fill(0)
      if (err instanceof Error) {
        throw err
      }
      throw new Error('附件读取失败。')
    }
  }

  async deleteImage(id: string, privateImage: boolean = true): Promise<void> {
    const path: string = this.imagePath(id, privateImage)
    const epoch: number = privateImage ? this.requireOpen() : 0
    if (this.imageWrites.has(path)) {
      throw new Error('附件正在保存，暂不能删除。')
    }
    if (await fileIo.access(path)) {
      if (privateImage) {
        this.confirmOpen(epoch)
      }
      await fileIo.unlink(path)
    }
  }
}

export const archiveVault: ArchiveVault = new ArchiveVault()
