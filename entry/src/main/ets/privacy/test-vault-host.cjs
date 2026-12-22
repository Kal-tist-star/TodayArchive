// Host-only tests: verify state, framing and cryptographic behavior using Node
// implementations of the platform interfaces. Not a test of the real API 20
// HUKS/ArkTS runtime. Run with Typescript resolvable via NODE_PATH.
const assert = require('node:assert/strict')
const crypto = require('node:crypto')
const fs = require('node:fs/promises')
const os = require('node:os')
const path = require('node:path')
const vm = require('node:vm')
const { readFileSync } = require('node:fs')
const ts = require('typescript')

const bytes = (data) => new Uint8Array(data)
const tags = { ALGORITHM: 1, KEY_SIZE: 2, PURPOSE: 3, BLOCK_MODE: 4, PADDING: 5, NONCE: 6, ASSOCIATED_DATA: 7, AE_TAG: 8 }
const HKS = Object.fromEntries(Object.entries(tags).map(([name, id]) => ['HUKS_TAG_' + name, id]))
const prop = (options, tag) => options.properties.find(p => p.tag === tag)?.value
const keyring = new Map()
const sessions = new Map()
let handle = 0
let testLockHook = null

function dataCipher(encrypt, key, iv, aad, tag) {
  const c = encrypt ? crypto.createCipheriv('aes-256-gcm', key, iv) : crypto.createDecipheriv('aes-256-gcm', key, iv)
  c.setAAD(aad)
  if (!encrypt) c.setAuthTag(tag)
  return c
}

const huks = {
  HuksTag: HKS,
  HuksKeyAlg: { HUKS_ALG_AES: 1 },
  HuksKeySize: { HUKS_AES_KEY_SIZE_256: 256 },
  HuksKeyPurpose: { HUKS_KEY_PURPOSE_ENCRYPT: 1, HUKS_KEY_PURPOSE_DECRYPT: 2 },
  HuksCipherMode: { HUKS_MODE_GCM: 3 },
  HuksKeyPadding: { HUKS_PADDING_NONE: 0 },
  isKeyItemExist: async alias => keyring.has(alias),
  generateKeyItem: async alias => { keyring.set(alias, crypto.randomBytes(32)) },
  async initSession(alias, options) {
    const token = ++handle
    sessions.set(token, [alias, options])
    return { handle: token }
  },
  async finishSession(token, options) {
    const [alias, saved] = sessions.get(token)
    sessions.delete(token)
    const key = keyring.get(alias)
    const encrypt = prop(saved, tags.PURPOSE) === 1
    const c = dataCipher(encrypt, key, prop(saved, tags.NONCE), prop(saved, tags.ASSOCIATED_DATA), prop(saved, tags.AE_TAG))
    const body = Buffer.concat([c.update(options.inData), c.final()])
    return { outData: bytes(encrypt ? Buffer.concat([body, c.getAuthTag()]) : body) }
  },
  async abortSession(token) { sessions.delete(token) }
}

const cryptoFramework = {
  CryptoMode: { ENCRYPT_MODE: 1, DECRYPT_MODE: 2 },
  createRandom: () => ({ generateRandomSync: n => ({ data: bytes(crypto.randomBytes(n)) }) }),
  createKdf: () => ({
    async generateSecret(o) {
      return { data: bytes(crypto.pbkdf2Sync(o.password, o.salt, o.iterations, o.keySize, 'sha256')) }
    }
  }),
  createSymKeyGenerator: () => ({ convertKey: async o => bytes(o.data) }),
  createCipher: () => {
    let c
    let encrypt
    return {
      async init(mode, key, p) {
        encrypt = mode === 1
        c = dataCipher(encrypt, key, p.iv.data, p.aad.data, p.authTag.data)
      },
      async update(input) { return { data: bytes(c.update(input.data)) } },
      async doFinal() {
        c.final()
        if (!encrypt && testLockHook) testLockHook()
        return encrypt ? { data: bytes(c.getAuthTag()) } : null
      }
    }
  }
}

let failPinFlush = false
const pref = new Map()
const preferences = {
  async getPreferences() {
    return {
      has: async k => pref.has(k),
      get: async (k, fallback) => pref.has(k) ? pref.get(k) : fallback,
      put: async (k, v) => { pref.set(k, v) },
      flush: async () => {
        if (failPinFlush && --failPinFlush === 0) throw new Error('test flush failure')
      }
    }
  }
}

const files = new Map()
const fileIo = {
  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, CREATE: 2, TRUNC: 4 },
  async open(name, mode) {
    const f = await fs.open(name, mode === 0 ? 'r' : 'w')
    files.set(f.fd, f)
    return { fd: f.fd }
  },
  stat: async fd => files.get(fd).stat(),
  read: async (fd, b) => (await files.get(fd).read(Buffer.from(b))).bytesRead,
  write: async (fd, b) => (await files.get(fd).write(Buffer.from(b))).bytesWritten,
  fsync: async fd => files.get(fd).sync(),
  async close(handle) {
    const f = files.get(handle.fd)
    files.delete(handle.fd)
    await f.close()
  },
  async access(name) {
    try { await fs.access(name); return true } catch (e) { if (e.code === 'ENOENT') return false; throw e }
  },
  rename: fs.rename,
  unlink: fs.unlink
}

let picked = []
const photoAccessHelper = {
  PhotoSelectOptions: class {},
  PhotoViewMIMETypes: { IMAGE_TYPE: 1 },
  PhotoViewPicker: class { async select() { return { photoUris: picked } } }
}

const util = {
  TextEncoder: { create: () => ({ encodeInto: text => bytes(Buffer.from(text, 'utf8')) }) },
  TextDecoder: { create: () => ({ decodeWithStream: b => Buffer.from(b).toString('utf8') }) },
  Base64Helper: class {
    encodeToStringSync(b) { return Buffer.from(b).toString('base64') }
    decodeSync(text) { return bytes(Buffer.from(text, 'base64')) }
  }
}

const platform = {
  '@kit.AbilityKit': {},
  '@kit.ArkData': { preferences },
  '@kit.ArkTS': { util },
  '@kit.CoreFileKit': { fileIo },
  '@kit.CryptoArchitectureKit': { cryptoFramework },
  '@kit.MediaLibraryKit': { photoAccessHelper },
  '@kit.UniversalKeystoreKit': { huks }
}
const source = readFileSync(path.join(__dirname, 'ArchiveVault.ets'), 'utf8')
const transpiled = ts.transpileModule(source, {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  fileName: 'ArchiveVault.ts'
}).outputText
const exportsBox = {}
vm.runInNewContext(transpiled, { exports: exportsBox, require: (name) => platform[name],
  Uint8Array, ArrayBuffer, Array, Date, Set, Error })
const { ArchiveVault } = exportsBox

;(async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'archive-privacy-test-'))
  try {
    const a = new ArchiveVault()
    await Promise.all([a.initialize({ filesDir: dir }), a.initialize({ filesDir: dir })])
    assert.equal(a.hasPin(), false)
    await assert.rejects(a.sealText('entry-1', 'not stored'))
    await assert.rejects(a.configurePin('1234'))
    const fakeJpeg = bytes([255, 216, 255, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
    assert.equal(await a.pickImage(), undefined)
    await fs.writeFile(path.join(dir, 'source.jpg'), fakeJpeg)
    picked = [path.join(dir, 'source.jpg')]
    assert.deepEqual(await a.pickImage(), fakeJpeg)
    await a.storeImage('public_a', fakeJpeg, false)
    assert.deepEqual(await a.readImage('public_a', false), fakeJpeg)
    await assert.rejects(a.storeImage('public_a', fakeJpeg, false))
    await assert.rejects(a.storeImage('../escape', fakeJpeg, false))
    await assert.rejects(a.storeImage('bad-type', bytes([1, 2, 3]), false))
    const sensitive = '真实中文、emoji ✨：不可落盘为明文'
    await a.configurePin('883716')
    const sealed = await a.sealText('entry-1', sensitive)
    assert.notEqual(sealed, await a.sealText('entry-1', sensitive), 'fresh nonce and fresh key')
    assert.equal(await a.openText('entry-1', sealed), sensitive)
    assert.ok(!Buffer.from(sealed, 'base64').includes(Buffer.from(sensitive)))
    assert.ok(!JSON.stringify([...pref]).includes('883716'))
    await assert.rejects(a.openText('entry-2', sealed), 'record-ID binding')
    const modified = Buffer.from(sealed, 'base64')
    modified[modified.length - 1] ^= 1
    await assert.rejects(a.openText('entry-1', modified.toString('base64')), /无法认证/)
    await a.storeImage('private_a', fakeJpeg)
    assert.deepEqual(await a.readImage('private_a'), fakeJpeg)
    assert.ok(!(await fs.readFile(path.join(dir, 'today_archive_priv_private_a.enc'))).includes(fakeJpeg))
    await assert.rejects(a.readImage('private_a', false), 'privacy-mode binding')
    await a.deleteImage('private_a', false)
    assert.deepEqual(await a.readImage('private_a'), fakeJpeg, 'public delete cannot reach private path')
    testLockHook = () => a.lock()
    await assert.rejects(a.openText('entry-1', sealed), /已锁定/)
    testLockHook = null
    assert.equal(a.isUnlocked(), false)
    await assert.rejects(a.readImage('private_a'))
    assert.equal(await a.unlock('999999'), false)
    assert.equal(await a.unlock('883716'), true)
    const restarted = new ArchiveVault()
    await restarted.initialize({ filesDir: dir })
    assert.equal(restarted.hasPin(), true)
    assert.equal(restarted.isUnlocked(), false)
    await assert.rejects(restarted.openText('entry-1', sealed))
    for (let i = 0; i < 5; i++) assert.equal(await restarted.unlock('999999'), false)
    await assert.rejects(restarted.unlock('883716'), /稍后/)
    pref.set('pin_cooldown_until', 0)
    assert.equal(await restarted.unlock('883716'), true)
    assert.equal(await restarted.openText('entry-1', sealed), sensitive)
    assert.equal(await restarted.changePin('999999', '654321'), false)
    failPinFlush = 2
    await assert.rejects(restarted.changePin('883716', '654321'), /原 PIN 已恢复/)
    assert.equal(await restarted.unlock('883716'), true)
    assert.equal(await restarted.changePin('883716', '654321'), true)
    assert.equal(restarted.isUnlocked(), false)
    const changed = new ArchiveVault()
    await changed.initialize({ filesDir: dir })
    assert.equal(await changed.unlock('883716'), false)
    assert.equal(await changed.unlock('654321'), true)
    assert.equal(await changed.openText('entry-1', sealed), sensitive)
    assert.deepEqual(await changed.readImage('private_a'), fakeJpeg)
    assert.equal(await restarted.changePin('654321', '883716'), true)
    assert.equal(await restarted.unlock('883716'), true)
    const local = await restarted.wrapLocal('draft', sensitive)
    assert.equal(local.includes(sensitive), false)
    assert.equal(await restarted.unwrapLocal('draft', local), sensitive)
    await assert.rejects(restarted.unwrapLocal('backup', local))
    restarted.lock()
    await assert.rejects(restarted.unwrapLocal('draft', local))
    assert.equal(await restarted.unlock('883716'), true)
    await restarted.deleteImage('private_a')
    await assert.rejects(restarted.readImage('private_a'))
    assert.equal(files.size, 0)
    const lostKey = new ArchiveVault()
    await lostKey.initialize({ filesDir: dir })
    keyring.clear()
    await assert.rejects(lostKey.unlock('883716'), /密钥不可用/)
    assert.equal(keyring.size, 0, 'lost key is never silently recreated')
    console.log('PASS host adapter: GCM round trip, ciphertext tamper and cross-ID rejection, PIN failure/cooldown/restart, async relock, encrypted photo modes/sandbox cleanup.')
  } finally {
    await fs.rm(dir, { recursive: true, force: true })
  }
})().catch(e => { console.error(e); process.exitCode = 1 })
