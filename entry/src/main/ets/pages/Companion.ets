import { KeyboardAvoidMode as ChatKeyboardMode } from '@ohos.arkui.UIContext'
import { http } from '@kit.NetworkKit'
import { preferences } from '@kit.ArkData'
import { archiveVault } from '../privacy/ArchiveVault'
import { offerTea, JournalChat, Turn, initialChat, requestBody, validEndpoint, readReply, greetingFor } from '../model/Companion'

@Extend(Button)
function paperButton() {
  .fontSize(13).fontColor('#563a27').backgroundColor('#fff8e9').borderRadius(9)
  .padding({left:11,right:11,top:9,bottom:9}).border({width:1,color:'#decaab'})
}

@Extend(TextInput)
function paperInput() {
  .height(44).border({width:1,color:'#e0cba9'}).fontSize(14).backgroundColor('#fffdf6').fontColor('#513923').borderRadius(8)
}

@Extend(Button)
function mainAction() {
  .height(44).backgroundColor('#586b42').fontColor('#fffbed').fontSize(15).fontWeight(FontWeight.Medium).borderWidth(0)
}

@Extend(Button)
function quietAction() {
  .fontSize(13).padding({left:9,right:9}).height(38).backgroundColor(Color.Transparent).fontColor('#655134')
}

@Styles
function sheet() {
  .width('100%').padding(16).backgroundColor('#fff8e9').borderRadius(14).border({width:1,color:'#e2ccaa'})
}

@Component
export struct Companion {
  leave: () => void = () => {}
  outfit: number = 0
  diary: string = ''
  settings: boolean = false
  @State chat: JournalChat = initialChat()
  @State page: number = 0
  @State ready: boolean = false
  @State busy: boolean = false
  @State notice: string = '正在翻开手账…'
  @State input: string = ''
  @State answer: string = ''
  @State memory: string = ''
  @State editing: number = -1
  @State endpoint: string = ''
  @State model: string = ''
  @State token: string = ''
  @State confirm: string = ''
  @State shown: number = 6
  @State welcome: string = ''
  private db?: preferences.Preferences
  private client?: http.HttpRequest
  private previousAvoid: ChatKeyboardMode = ChatKeyboardMode.OFFSET
  private gone: boolean = false
  private scroll: Scroller = new Scroller()

  aboutToAppear(): void {
    this.previousAvoid = this.getUIContext().getKeyboardAvoidMode()
    this.getUIContext().setKeyboardAvoidMode(ChatKeyboardMode.RESIZE)
    this.loadChat()
  }

  aboutToDisappear(): void {
    this.getUIContext().setKeyboardAvoidMode(this.previousAvoid)
    this.gone = true
    this.client?.destroy()
    this.client = undefined
    this.token = ''
    this.chat = initialChat()
  }

  private active(): boolean {
    return !this.gone && (!archiveVault.hasPin() || archiveVault.isUnlocked())
  }

  private async loadChat(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext()
      if (!context) { throw new Error() }
      this.db = await preferences.getPreferences(context,{name:'xingli_v3'})
      const data = this.db.getSync('sealed','')
      if (typeof data !== 'string') { throw new Error() }
      const saved = data ? JSON.parse(await archiveVault.unwrapLocal('companion',data)) as JournalChat : initialChat()
      if (!this.active() || !Array.isArray(saved.turns) || !Array.isArray(saved.memories)) { throw new Error() }
      this.welcome = greetingFor(saved.turns.length >= 2 ? saved.turns[saved.turns.length-2].content : '',new Date().getHours())
      this.chat = saved
      this.page = this.settings || !saved.enabled ? 1 : 0
      this.endpoint = saved.endpoint
      this.model = saved.model
      this.ready = true
      this.notice = ''
      this.toEnd()
    } catch (_) { this.notice = '无法解锁陪伴资料，请返回后重新验证。' }
  }

  private copyChat(): JournalChat {
    return JSON.parse(JSON.stringify(this.chat)) as JournalChat
  }

  private async persist(next: JournalChat): Promise<boolean> {
    this.busy = true
    try {
      const packet = await archiveVault.wrapLocal('companion',JSON.stringify(next))
      if (!this.db || !this.active()) { throw new Error() }
      this.db.putSync('sealed',packet)
      this.db.flushSync()
      this.chat = next
      this.notice = ''
      this.confirm = ''
      return true
    } catch (_) {
      this.notice = '本机保存失败，请检查空间或重新解锁。'
      return false
    } finally { this.busy = false }
  }

  private async configure(action: string): Promise<void> {
    const next = this.copyChat()
    if (action === 'on') {
      if (!validEndpoint(this.endpoint.trim()) || !this.model.trim()) {
        this.notice = '请填完整的 HTTPS 接口地址和模型名。'
        return
      }
      if (this.endpoint.trim() !== next.endpoint && !this.token.trim()) {
        this.notice = '更换地址后请重新输入对应的密钥。'
        return
      }
      next.key = this.token.trim() || next.key
      if (!/^[!-~]+$/.test(next.key)) { this.notice = '请输入有效的 API Key。'; return }
      next.endpoint = this.endpoint.trim()
      next.model = this.model.trim()
      next.enabled = true
    } else if (action === 'off') {
      next.enabled = false
      next.key = ''
    } else {
      next.turns = []
    }
    if (await this.persist(next)) {
      if (action === 'clear') { this.welcome = greetingFor('',new Date().getHours()) }
      this.token = ''
      this.endpoint = next.endpoint
      this.model = next.model
      this.notice = action === 'on' ? '已启用。可以测试连接或开始聊天。' :
        action === 'off' ? 'AI 已关闭，已移除密钥。' : '本机聊天记录已清空。'
    }
  }

  private async writeMemory(remove: number = -1): Promise<void> {
    const next = this.copyChat()
    if (remove >= 0) { next.memories.splice(remove,1) }
    else if (!this.memory.trim()) { this.notice = '先写下一件想让我记住的事吧。'; return }
    else if (this.editing >= 0) { next.memories[this.editing] = this.memory.trim() }
    else if (next.memories.length < 20) { next.memories.push(this.memory.trim()) }
    else { this.notice = '已存 20 条，请先整理记忆。'; return }
    if (await this.persist(next)) { this.memory = ''; this.editing = -1 }
  }

  private toEnd(): void {
    setTimeout(() => {
      if (this.active() && this.page === 0 && !this.diary && this.chat.enabled) { this.scroll.scrollEdge(Edge.Bottom) }
    },100)
  }

  private async send(mode: string): Promise<void> {
    if (this.busy || !this.ready || !this.active() || !this.chat.enabled) { return }
    if (mode === 'test' && (this.endpoint !== this.chat.endpoint || this.model !== this.chat.model || this.token)) {
      this.notice = '请先保存修改，再测试连接。'
      return
    }
    const content = mode === 'diary' ? this.diary : this.input.trim()
    if (mode !== 'test' && !content) { this.notice = '先写点什么吧。'; return }
    this.busy = true
    this.notice = '星璃正在读信…'
    let status: number = 0
    try {
      const req = http.createHttp()
      this.client = req
      const response = await req.request(this.chat.endpoint,{
        method:http.RequestMethod.POST, header:{'Content-Type':'application/json','Authorization':'Bearer '+this.chat.key},
        extraData:requestBody(this.chat,mode,content), usingCache:false, connectTimeout:12000,readTimeout:45000,
        maxLimit:1048576,expectDataType:http.HttpDataType.STRING
      })
      if (!this.active()) { return }
      status = response.responseCode
      if (status !== 200 || typeof response.result !== 'string') { throw new Error() }
      const result = readReply(response.result)
      if (mode === 'test') { this.notice = '连接成功，已收到模型回复。'; return }
      if (mode === 'diary') { this.answer = result; this.notice = ''; return }
      const next = this.copyChat()
      const now = new Date()
      const stamp = now.toTimeString().slice(0,5)
      const last = next.turns.length>=2 ? next.turns[next.turns.length-2].time : ''
      next.turns.push({role:'user',content:content,time:last===stamp?'':stamp},
        {role:'assistant',content:result,tea:offerTea(next.turns,content)})
      next.turns = next.turns.slice(-100)
      if (await this.persist(next)) { this.input = ''; this.toEnd() }
    } catch (_) {
      this.notice = status === 401 || status === 403 ? '认证失败，请核对密钥和模型权限。' :
        status === 429 ? '请求频繁或额度不足，请稍后重试。' :
        status ? '接口未返回有效回复，请检查模型与地址（'+status+'）。' : '连接失败，请检查网络及接口地址。'
    } finally {
      this.client?.destroy()
      this.client = undefined
      this.busy = false
    }
  }

  @Builder
  Label(title: string) {
    Text(title).fontSize(13).fontColor('#745338').fontWeight(FontWeight.Medium).width('100%')
  }

  @Builder
  Hint(note: string) {
    Text(note).fontSize(12).lineHeight(19).fontColor('#75573c').width('100%')
  }

  @Builder
  SettingsPanel() {
    Column({space:8}) {
      Row({space:8}) {
        Image($rawfile('icons/gear.png')).width(25).height(25).borderRadius(13)
        Text('连接设置').fontFamily('ArchiveHand').fontSize(21).fontColor('#533421').layoutWeight(1)
        Text(this.chat.enabled?'已启用':'未启用').fontSize(12).fontColor(this.chat.enabled?'#455b31':'#765338')
      }.width('100%').margin({bottom:4})
      this.Label('服务地址 · OpenAI 兼容')
      TextInput({text:this.endpoint,placeholder:'https://…/chat/completions'}).paperInput().maxLength(240)
        .accessibilityText('服务地址').onChange((v:string) => {this.endpoint=v})
      this.Label('模型名称')
      TextInput({text:this.model,placeholder:'输入模型名称'}).paperInput().maxLength(100)
        .accessibilityText('模型名称').onChange((v:string) => {this.model=v})
      this.Label('API 密钥')
      TextInput({text:this.token,placeholder:this.chat.key?'已保存，留空沿用':'输入 API Key'}).paperInput()
        .type(InputType.Password).maxLength(512).accessibilityText('API 密钥').onChange((v:string) => {this.token=v})
      this.Hint('聊天会发送本条、最近 6 轮对话和已存记忆，不会自动读取日记。')
      this.Hint('密钥仅在本机加密保存。请使用可信服务，测试会发送固定问候，服务商可能计费并保留请求。')
      Row({space:10}) {
        Button('保存并启用').paperButton().mainAction().layoutWeight(3).onClick(() => {this.configure('on')})
        Button('测试连接').paperButton().layoutWeight(2).enabled(this.chat.enabled).onClick(() => {this.send('test')})
      }.width('100%').margin({top:5})
    }.sheet()
    if (this.chat.enabled || this.chat.turns.length) {
      Flex({wrap:FlexWrap.Wrap,justifyContent:FlexAlign.SpaceAround}) {
        if (this.chat.enabled) {
          Button('关闭 AI 并移除密钥').quietAction().onClick(() => {this.configure('off')})
        }
        if (this.chat.turns.length) {
          Button(this.confirm==='clear'?'确认清空聊天':'清空本机聊天').quietAction().fontColor('#923e30').onClick(() => {
            if (this.confirm==='clear') {this.configure('clear')} else {this.confirm='clear'}
          })
        }
      }.width('100%')
    }
  }

  @Builder
  MemoryPanel() {
    Column({space:11}) {
      Row({space:8}) {
        Image($rawfile('replica/books-soft.png')).objectFit(ImageFit.Contain).width(30).height(30)
        Text('星璃的记忆簿').fontFamily('ArchiveHand').fontSize(22).fontColor('#533421').layoutWeight(1)
        Text(this.chat.memories.length+' / 20').fontSize(13).fontColor('#736046')
      }.width('100%')
      this.Hint('长按自己的消息可加入记忆。每次聊天都会带上这些记忆。忘记一件事后，原聊天仍会保留。')
      TextInput({text:this.memory,placeholder:'比如，我喜欢在雨天读书'}).paperInput().maxLength(120)
        .onChange((v:string) => {this.memory=v})
      Row({space:8}) {
        if (this.editing>=0) {
          Button('取消').paperButton().onClick(()=>{this.editing=-1;this.memory=''})
        }
        Button(this.editing<0?'记住这件事':'保存修改').paperButton().mainAction().layoutWeight(1)
          .onClick(() => {this.writeMemory()})
      }.width('100%')
    }.sheet()
    if (!this.chat.memories.length) {
      Column({space:8}) {
        Image($rawfile('replica/books-soft.png')).width(68).height(60).objectFit(ImageFit.Contain)
        Text('第一页，留给你最想记住的事。').fontFamily('ArchiveHand').fontSize(17).fontColor('#765136')
      }.width('100%').padding(18)
    }
    ForEach(this.chat.memories,(fact:string,n:number) => {
      Row({space:12}) {
        Text((n<9?'0':'')+(n+1)).fontFamily('ArchiveHand').fontSize(22).fontColor('#916133')
        Column({space:4}) {
          Text(fact).width('100%').fontSize(16).lineHeight(25).fontColor('#513923')
          Row() {
            Button('修改').quietAction().onClick(() => {this.memory=fact;this.editing=n})
            Button('忘记').quietAction().fontColor('#964d3e').onClick(() => {this.writeMemory(n)})
          }.alignSelf(ItemAlign.End)
        }.layoutWeight(1)
      }.width('100%').padding({left:15,right:10,top:14,bottom:5})
        .backgroundColor(n%2===0?'#fff5dc':'#edf0db').borderRadius(10)
        .border({width:{left:4},color:n%2===0?'#c79b59':'#87945d'})
    },(fact:string,n:number)=>n+'-'+fact)
  }

  @Builder
  LetterPanel() {
    Column({space:12}) {
      Row() {
        Text('致星璃').fontFamily('ArchiveHand').fontSize(24).fontColor('#713b27').layoutWeight(1)
        Image($rawfile('replica/leaf-soft.png')).objectFit(ImageFit.Contain).width(36).height(36).rotate({angle:9})
      }.width('100%')
      Text(this.diary).fontSize(16).lineHeight(28).fontColor('#513923').width('100%')
        .backgroundImage($rawfile('replica/ruled.png'),ImageRepeat.Y)
        .backgroundImageSize({width:'100%',height:28}).backgroundImagePosition(Alignment.TopStart)
      Text('✦  今日手记').fontFamily('ArchiveHand').fontSize(15).fontColor('#89613a').alignSelf(ItemAlign.End)
    }.sheet().backgroundColor('#fff5df').border({width:{left:4,top:1,right:1,bottom:1},color:'#d2af79'})
    this.Hint('只发送上面的公开标题和正文，不附图片、聊天或记忆。回信仅本次显示。')
    Button(this.answer?'再次发送给星璃':'确认发送给星璃').paperButton().mainAction().width('100%').onClick(() => {this.send('diary')})
    if (this.answer) {
      Column({space:10}) {
        Text('星璃的回信').fontFamily('ArchiveHand').fontSize(21).fontColor('#485835')
        Text(this.answer).fontSize(16).lineHeight(26).fontColor('#513923')
      }.sheet().backgroundColor('#eef1de')
    }
  }

  @Builder
  DisabledPanel() {
      Column({space:12}) {
        Image($rawfile('replica/books-soft.png')).width(72).height(68).objectFit(ImageFit.Contain)
        Text('还没开启 AI 陪伴').fontFamily('ArchiveHand').fontSize(22).fontColor('#513923')
        Text('配置完成后就能和星璃通信了。\n原来的离线对话随时可用。').textAlign(TextAlign.Center).fontSize(14).lineHeight(23).fontColor('#725136')
        Button('前往设置').paperButton().mainAction().width('100%').onClick(()=>{this.page=1})
      }.sheet().alignItems(HorizontalAlign.Center)
  }

  @Builder
  Portrait() {
    Stack() {
      Image($rawfile('wardrobe.png')).width(114).height(76).objectFit(ImageFit.Fill)
        .position({x:-(this.outfit%3)*38,y:-Math.floor(this.outfit/3)*38})
    }.width(38).height(38).clip(true).backgroundColor('#fff3da').borderRadius(19).border({width:1,color:'#cfaa73'})
  }

  private changePage(n:number): void {
    if (this.busy) { return }
    if (this.page===1) {
      this.token=''
      this.endpoint=this.chat.endpoint
      this.model=this.chat.model
    }
    this.page=n
    this.notice=''
    this.confirm=''
    this.toEnd()
  }

  @Builder
  Header() {
    Row({space:5}) {
      Button('‹').fontSize(31).height(44).width(36).padding(0).fontColor('#593822').backgroundColor(Color.Transparent)
        .accessibilityText('返回').onClick(()=>{this.leave()})
      this.Portrait()
      Text(this.page===2?'记忆簿':this.page===1?'陪伴设置':this.diary?'星璃的回信':'星璃')
        .fontFamily('ArchiveHand').fontSize(23).fontColor('#52341f').layoutWeight(1).margin({left:5})
      if (this.page!==0) {
        Button(this.diary?'回信':'聊天').quietAction().fontSize(15).onClick(()=>{this.changePage(0)})
      }
      if (this.page!==2) {
        Button() {
          Image($rawfile('icons/books.png')).width(26).height(26).borderRadius(6)
        }.width(40).height(44).padding(0).backgroundColor(Color.Transparent).accessibilityText('记忆簿').onClick(()=>{this.changePage(2)})
      }
      if (this.page!==1) {
        Button() {
          Image($rawfile('icons/gear.png')).width(26).height(26).borderRadius(13)
        }.width(40).height(44).padding(0).backgroundColor(Color.Transparent).accessibilityText('陪伴设置').onClick(()=>{this.changePage(1)})
      }
    }.width('100%').height(62).padding({left:5,right:9}).backgroundColor('#f8e7ca')
      .border({width:{bottom:1},color:'#dfc298'})
  }

  @Builder
  RememberMenu(text:string) {
    Menu() {
      MenuItem({content:'加入记忆'}).onClick(()=>{
        this.editing=-1
        this.memory=text.slice(0,120)
        this.changePage(2)
      })
    }
  }

  @Builder
  Bubble(turn:Turn) {
    if (turn.role==='user') {
      Text(turn.content).fontSize(17).fontFamily('ArchiveHand').lineHeight(25).fontColor('#fff9ed')
        .padding({left:16,right:16,top:10,bottom:10}).constraintSize({maxWidth:'81%'})
        .backgroundColor('#687844').borderRadius(21).alignSelf(ItemAlign.End)
        .accessibilityDescription('长按加入记忆')
        .bindContextMenu(this.RememberMenu.bind(this,turn.content),ResponseType.LongPress)
    } else {
      Row({space:11}) {
        this.Portrait()
        Column({space:12}) {
          Text(turn.content).fontSize(17).fontFamily('ArchiveHand').lineHeight(26).fontColor('#543622')
            .copyOption(CopyOptions.InApp).padding({top:6})
          if (turn.tea) {
            Image($rawfile('xingli-tea.png')).objectFit(ImageFit.Contain).width(130).height(130).alt('星璃捧着一杯热茶')
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.alignItems(VerticalAlign.Top).width('100%')
    }
  }

  @Builder
  Conversation() {
    Scroll(this.scroll) {
      Column({space:19}) {
        if (this.chat.turns.length>this.shown) {
          Button('查看更早对话').quietAction().onClick(()=>{this.shown+=10})
        }
        Row({space:11}) {
          this.Portrait()
          Text(this.welcome).fontFamily('ArchiveHand').fontSize(17).lineHeight(26).fontColor('#543622').layoutWeight(1)
        }.width('100%')
        ForEach(this.chat.turns.slice(-this.shown),(turn:Turn) => {
          if (turn.time) {
            Text(turn.time).fontSize(13).fontColor('#876342')
          }
          this.Bubble(turn)
        },(turn:Turn,n:number)=>n+'-'+turn.content+'-'+turn.time+'-'+turn.tea)
      }.width('100%').padding({top:18,left:15,right:15,bottom:18})
    }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Auto)
    Row({space:6}) {
      TextArea({text:this.input,placeholder:'和星璃说说话…'}).height(48).maxLength(1200).fontSize(16)
        .layoutWeight(1).backgroundColor(Color.Transparent).fontColor('#513923').onChange((v:string)=>{this.input=v})
      Button('↑').width(39).height(39).padding(0).fontSize(26).fontColor('#fffaec').backgroundColor('#687844')
        .accessibilityText('发送').onClick(()=>{this.send('chat')})
    }.width('93%').padding({left:4,right:6,top:2,bottom:2}).backgroundColor('#fff5df')
      .borderRadius(28).border({width:1,color:'#cfaa73'}).margin({top:5,bottom:13})
  }

  build() {
    Column() {
      this.Header()
      if (this.notice) {
        Text(this.notice).fontSize(13).fontColor('#814325').width('100%').padding(9).backgroundColor('#fff6df')
      }
      if (this.ready) {
        if (this.page===0 && this.chat.enabled && !this.diary) {
          this.Conversation()
        } else {
          Scroll() {
            Column({space:14}) {
              if (this.page===1) {
                this.SettingsPanel()
              } else if (this.page===2) {
                this.MemoryPanel()
              } else if (this.chat.enabled) {
                Text(this.chat.model+'  ·  '+this.chat.endpoint.split('/')[2]).fontSize(12).fontColor('#745637')
                this.LetterPanel()
              } else {
                this.DisabledPanel()
              }
            }.width('100%').padding(16)
          }.layoutWeight(1).width('100%').align(Alignment.Top)
        }
      }
    }.width('100%').height('100%').enabled(!this.busy)
  }
}
