import { KeyboardAvoidMode as ChatKeyboardMode } from '@ohos.arkui.UIContext'
import { http } from '@kit.NetworkKit'
import { preferences } from '@kit.ArkData'
import { FilePayloadStore } from '../model/FilePayloadStore'
import { archiveVault } from '../privacy/ArchiveVault'
import { offerTea, chatDraft, JournalChat, Turn, initialChat, requestBody, validEndpoint, readReply, greetingFor } from '../model/Companion'

@Extend(Button)
function paperButton() {
  .fontSize(14).fontColor('#513824').backgroundColor('#fff9eb').borderRadius(10)
  .padding({left:11,right:11,top:9,bottom:9}).border({width:1,color:'#decaab'})
}

@Extend(TextInput)
function paperInput() {
  .height(48).border({width:1,color:'#d6c39d'}).fontSize(15).backgroundColor('#fff9eb').fontColor('#513824').borderRadius(10)
}

@Extend(Button)
function mainAction() {
  .height(48).backgroundColor('#687a4c').fontColor('#fff9eb').fontSize(15).fontWeight(FontWeight.Medium).borderWidth(0)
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
  toDraft: (body: string) => void = (_body: string) => {}
  offline: () => void = () => {}
  hasDraft: boolean = false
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
  @State adding: boolean = false
  @State endpoint: string = ''
  @State model: string = ''
  @State token: string = ''
  @State confirm: string = ''
  @State shown: number = 6
  @State welcome: string = ''
  private payload?: FilePayloadStore
  private client?: http.HttpRequest
  private previousAvoid: ChatKeyboardMode = ChatKeyboardMode.OFFSET
  private gone: boolean = false
  private scroll: Scroller = new Scroller()
  private panelScroll: Scroller = new Scroller()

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
      const db = await preferences.getPreferences(context,{name:'xingli_v3'})
      this.payload = await FilePayloadStore.open(context, db, 'sealed', 'companion',
        (raw: string): void => { if (raw && !/^[A-Za-z0-9+/]+={0,2}$/.test(raw)) { throw new Error('陪伴资料格式异常。') } })
      const data = await this.payload.read()
      const saved = data ? JSON.parse(await archiveVault.unwrapLocal('companion',data)) as JournalChat : initialChat()
      if (!this.active() || !Array.isArray(saved.turns) || !Array.isArray(saved.memories)) { throw new Error() }
      this.welcome = greetingFor(saved.turns.length >= 2 ? saved.turns[saved.turns.length-2].content : '',new Date().getHours())
      this.chat = saved
      this.page = this.settings ? 1 : 0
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
      if (!this.payload || !this.active()) { throw new Error() }
      await this.payload.write(packet, (): boolean => this.active())
      if (!this.active()) { return false }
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
    if (await this.persist(next)) { this.memory = ''; this.editing = -1; this.adding = false }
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

  private prepareDraft(): void {
    if (!this.active() || !this.ready || this.busy || this.diary) { return }
    if (this.hasDraft) { this.notice = '已有未完成的草稿，请先在档案整理中处理。'; return }
    const body: string = chatDraft(this.chat.turns)
    if (!body) { this.notice = '还没有可以整理的聊天文字。'; return }
    this.toDraft(body)
  }

  @Builder
  Count(value: string, max: number) {
    Text(value.length.toString() + ' / ' + max.toString()).fontSize(11)
      .fontColor(value.length >= max ? '#9b4a40' : '#806f58').textAlign(TextAlign.End).width('100%')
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
  DividerLine() {
    Divider().strokeWidth(1).color('#d6c39d').width('100%')
  }

  @Builder
  SettingsPanel() {
    Column({space:10}) {
      Row() {
        Text('AI 连接').fontFamily('ArchiveHand').fontSize(21).fontColor('#513824').layoutWeight(1)
        Text(this.chat.enabled?'已启用':'未启用').fontSize(13).fontColor('#806f58')
      }.width('100%').margin({bottom:4})
      this.Label('服务地址 · OpenAI 兼容')
      TextInput({text:this.endpoint,placeholder:'https://…/chat/completions'}).paperInput().maxLength(240)
        .fontSize(13).accessibilityText('服务地址').onChange((v:string) => {this.endpoint=v})
      this.Count(this.endpoint,240)
      this.Label('模型名称')
      TextInput({text:this.model,placeholder:'输入模型名称'}).paperInput().maxLength(100)
        .accessibilityText('模型名称').onChange((v:string) => {this.model=v})
      this.Count(this.model,100)
      this.Label('API Key（最多 512 字符）')
      TextInput({text:this.token,placeholder:this.chat.key?'已保存，留空沿用':'请输入你的密钥'}).paperInput()
        .type(InputType.Password).maxLength(512).accessibilityText('API 密钥').onChange((v:string) => {this.token=v})
      Button('保存并启用').paperButton().mainAction().width('100%').margin({top:8})
        .onClick(() => {this.configure('on')})
      Button('测试连接').paperButton().fontColor('#687a4c').height(45).width('100%')
        .enabled(this.chat.enabled).onClick(() => {this.send('test')})
      this.Hint('密钥加密保存在本机。测试可能产生费用，服务商可能保留请求。')
      this.Hint('聊天会发送本条消息、最近 6 轮对话和已存记忆，不会自动读取日记。')
      this.DividerLine()
      Text('数据管理').fontFamily('ArchiveHand').fontSize(20).fontColor('#513824').width('100%')
      Button(this.confirm==='clear'?'再次确认清空聊天':'清空本机聊天  ›')
        .quietAction().fontColor('#9d5342').width('100%').height(44)
        .enabled(this.chat.turns.length>0).onClick(() => {
          if (this.confirm==='clear') {this.configure('clear')} else {this.confirm='clear'}
        })
      Button('关闭 AI 并移除密钥  ›').quietAction().fontColor('#9d5342').width('100%').height(44)
        .enabled(this.chat.enabled).onClick(() => {this.configure('off')})
    }.width('100%').alignItems(HorizontalAlign.Start).padding({bottom:8})
  }

  @Builder
  MemoryPanel() {
    Column({space:11}) {
      Row() {
        Text('记住的事').fontFamily('ArchiveHand').fontSize(21).fontColor('#513824').layoutWeight(1)
        Text(this.chat.memories.length+' / 20').fontSize(13).fontColor('#806f58')
      }.width('100%')
      this.Hint('由你确认、修改或忘记。每次聊天都会使用这些记忆。')
      this.DividerLine()
      if (!this.chat.memories.length) {
        Text('第一页，留给你最想记住的事。').fontSize(15).fontColor('#806f58')
          .width('100%').padding({top:14,bottom:14})
      }
      ForEach(this.chat.memories,(fact:string,n:number) => {
        Column({space:0}) {
          Row({space:14}) {
            Text((n<9?'0':'')+(n+1)).fontFamily('ArchiveHand').fontSize(21).fontColor('#687a4c').width(30)
            Column({space:6}) {
              Text(fact).width('100%').fontSize(16).lineHeight(25).fontColor('#513824')
              Text('已确认保存').fontSize(12).fontColor('#806f58').width('100%')
              Row({space:5}) {
                Button('修改').quietAction().fontColor('#687a4c').onClick(() => {
                  this.memory=fact;this.editing=n;this.adding=true;this.toMemoryEditor()
                })
                Button('忘记').quietAction().fontColor('#9d5342').onClick(() => {this.writeMemory(n)})
              }.width('100%')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%').alignItems(VerticalAlign.Top).padding({top:10,bottom:4})
          this.DividerLine()
        }.width('100%')
      },(fact:string,n:number)=>n+'-'+fact)
      if (this.adding || this.editing>=0) {
        TextInput({text:this.memory,placeholder:'比如，我喜欢在雨天读书'}).paperInput().maxLength(120)
          .accessibilityText('记忆内容').onChange((v:string) => {this.memory=v})
        this.Count(this.memory,120)
        Row({space:8}) {
          Button('取消').paperButton().onClick(()=>{this.editing=-1;this.memory='';this.adding=false})
          Button(this.editing<0?'记住这件事':'保存修改').paperButton().mainAction().layoutWeight(1)
            .onClick(() => {this.writeMemory()})
        }.width('100%')
      } else {
        Button('＋ 添加一条记忆').paperButton().fontColor('#687a4c').fontSize(16).height(52).width('100%')
          .margin({top:12}).enabled(this.chat.memories.length<20).onClick(()=>{
            this.editing=-1;this.memory='';this.adding=true;this.toMemoryEditor()
          })
      }
      this.Hint('忘记后，原聊天仍会保留在本机。')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  LetterPanel() {
    Text('发送前预览').fontFamily('ArchiveHand').fontSize(21).fontColor('#513824').width('100%')
    this.Hint('只发送这一篇公开日记的标题和正文，不附图片、聊天或其他记忆。')
    this.Hint('本次接收方：'+this.chat.endpoint.split('/')[2]+' · '+this.chat.model)
    Column({space:12}) {
      Text(this.diary.split('\n')[0]).fontFamily('ArchiveHand').fontSize(22).fontColor('#513824').width('100%')
      Text('本次选中的日记').fontSize(12).fontColor('#806f58').width('100%')
      this.DividerLine()
      Text(this.diary.indexOf('\n')>=0?this.diary.slice(this.diary.indexOf('\n')+1):'')
        .fontSize(16).lineHeight(28).fontColor('#513824').width('100%').copyOption(CopyOptions.InApp)
    }.sheet().backgroundColor('#fff9eb').border({width:1,color:'#d6c39d'})
    Button(this.answer?'再次发送给星璃':'确认发送给星璃').paperButton().mainAction().width('100%').onClick(() => {this.send('diary')})
    this.Hint('回信只显示在本次页面，不写入聊天记录或记忆。')
    if (this.answer) {
      this.DividerLine()
      Row({space:10}) {
        this.Portrait()
        Text('星璃的回信').fontFamily('ArchiveHand').fontSize(21).fontColor('#687a4c').layoutWeight(1)
      }.width('100%')
      Text(this.answer).fontSize(16).lineHeight(26).fontColor('#513824').width('100%')
        .copyOption(CopyOptions.InApp).padding(16).backgroundColor('#fff9eb').borderRadius(12)
    }
  }

  @Builder
  DisabledPanel() {
      Column({space:12}) {
        Image($rawfile('replica/books-soft.png')).width(72).height(68).objectFit(ImageFit.Contain)
        Text('还没开启 AI 陪伴').fontFamily('ArchiveHand').fontSize(22).fontColor('#513923')
        Text('配置完成后就能和星璃通信了。\n原来的离线对话随时可用。').textAlign(TextAlign.Center).fontSize(14).lineHeight(23).fontColor('#725136')
        Button('前往设置').paperButton().mainAction().width('100%').onClick(()=>{this.page=1})
        Button('离线互动').paperButton().width('100%').onClick(()=>{this.offline()})
      }.sheet().alignItems(HorizontalAlign.Center)
  }

  @Builder
  Portrait() {
    Stack() {
      Image($rawfile('wardrobe.png')).width(114).height(76).objectFit(ImageFit.Fill)
        .position({x:-(this.outfit%3)*38,y:-Math.floor(this.outfit/3)*38})
    }.width(38).height(38).clip(true).backgroundColor('#fff3da').borderRadius(19).border({width:1,color:'#cfaa73'})
  }

  private toMemoryEditor(): void {
    setTimeout(() => {
      if (this.active() && this.page===2 && this.adding) { this.panelScroll.scrollEdge(Edge.Bottom) }
    },100)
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
    Row({space:7}) {
      Button('‹').fontSize(31).height(44).width(40).padding(0).fontColor('#513824').backgroundColor(Color.Transparent)
        .accessibilityText('返回').onClick(()=>{this.leave()})
      if (this.page===0 && !this.diary) {
        this.Portrait()
        Column({space:2}) {
          Text('星璃').fontFamily('ArchiveHand').fontSize(23).fontColor('#513824')
          Text('档案馆 · 陪你聊一会儿').fontSize(11).fontColor('#806f58')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button() {
          Image($rawfile('icons/books.png')).width(26).height(26).borderRadius(6)
        }.width(40).height(44).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText('记忆簿').onClick(()=>{this.changePage(2)})
        Button() {
          Image($rawfile('icons/gear.png')).width(26).height(26).borderRadius(13)
        }.width(40).height(44).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText('陪伴设置').onClick(()=>{this.changePage(1)})
      } else {
        Text(this.page===2?'星璃的记忆簿':this.page===1?'陪伴设置':'写给星璃看')
          .fontFamily('ArchiveHand').fontSize(21).fontColor('#513824').layoutWeight(1).maxLines(1)
          .textOverflow({overflow:TextOverflow.Ellipsis})
        if (this.page!==0) {
          Button(this.diary?'回信':'聊天').quietAction().fontSize(15).onClick(()=>{this.changePage(0)})
        }
        if (this.page!==2) {
          Button() {
            Image($rawfile('icons/books.png')).width(24).height(24).borderRadius(6)
          }.width(38).height(44).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText('记忆簿').onClick(()=>{this.changePage(2)})
        }
        if (this.page!==1) {
          Button() {
            Image($rawfile('icons/gear.png')).width(24).height(24).borderRadius(12)
          }.width(38).height(44).padding(0).backgroundColor(Color.Transparent)
            .accessibilityText('陪伴设置').onClick(()=>{this.changePage(1)})
        }
      }
    }.width('100%').height(66).padding({left:5,right:9}).backgroundColor('#f3e6ce')
      .border({width:{bottom:1},color:'#d6c39d'})
  }

  @Builder
  RememberMenu(text:string) {
    Menu() {
      MenuItem({content:'整理这一条为草稿'}).onClick(()=>{
        if (this.hasDraft) { this.notice = '已有未完成的草稿，请先处理。'; return }
        if (text.trim() && text.length <= 1200) { this.toDraft(text) }
      })
      MenuItem({content:'加入记忆'}).onClick(()=>{
        this.editing=-1
        this.memory=text.slice(0,120)
        this.adding=true
        this.changePage(2)
        this.toMemoryEditor()
      })
    }
  }

  @Builder
  Bubble(turn:Turn) {
    if (turn.role==='user') {
      Text(turn.content).fontSize(16).lineHeight(24).fontColor('#fff9eb')
        .padding({left:16,right:16,top:10,bottom:10}).constraintSize({maxWidth:'81%'})
        .backgroundColor('#687a4c').borderRadius(15).alignSelf(ItemAlign.End)
        .accessibilityDescription('长按加入记忆')
        .bindContextMenu(this.RememberMenu.bind(this,turn.content),ResponseType.LongPress)
    } else {
      Row({space:11}) {
        this.Portrait()
        Column({space:12}) {
          Text(turn.content).fontSize(16).lineHeight(25).fontColor('#513824')
            .copyOption(CopyOptions.InApp).padding({left:12,right:12,top:10,bottom:10})
            .constraintSize({maxWidth:'100%'}).backgroundColor('#fff9eb').borderRadius(12)
          if (turn.tea) {
            Image($rawfile('xingli-tea.png')).objectFit(ImageFit.Contain).width(136).height(136).alt('星璃捧着一杯热茶')
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.alignItems(VerticalAlign.Top).width('100%')
    }
  }

  @Builder
  Conversation() {
    Row({space:8}) {
      Text('想聊天就聊天，想存下来再确认').fontSize(12).fontColor('#806f58').layoutWeight(1)
      Button('整理这段话').paperButton().fontSize(12).onClick(()=>{this.prepareDraft()})
    }.width('100%').padding({left:15,right:15,top:7,bottom:5})
    Scroll(this.scroll) {
      Column({space:19}) {
        if (this.chat.turns.length>this.shown) {
          Button('查看更早对话').quietAction().onClick(()=>{this.shown+=10})
        }
        Row({space:11}) {
          this.Portrait()
          Column() {
            Text(this.welcome).fontSize(16).lineHeight(25).fontColor('#513824')
              .padding({left:12,right:12,top:10,bottom:10}).backgroundColor('#fff9eb').borderRadius(12)
              .constraintSize({maxWidth:'100%'})
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%')
        ForEach(this.chat.turns.slice(-this.shown),(turn:Turn) => {
          if (turn.time) {
            Text(turn.time).fontSize(12).fontColor('#806f58')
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
    }.width('93%').padding({left:4,right:6,top:2,bottom:2}).backgroundColor('#fff9eb')
      .borderRadius(28).border({width:1,color:'#d6c39d'}).margin({top:5,bottom:2})
    Row() { this.Count(this.input,1200) }.width('93%').padding({right:8,bottom:9})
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
          Scroll(this.panelScroll) {
            Column({space:14}) {
              if (this.page===1) {
                this.SettingsPanel()
              } else if (this.page===2) {
                this.MemoryPanel()
              } else if (this.chat.enabled) {
                this.LetterPanel()
              } else {
                this.DisabledPanel()
              }
            }.width('100%').padding(16)
          }.layoutWeight(1).width('100%').align(Alignment.Top)
        }
      }
    }.width('100%').height('100%').backgroundColor('#faf0dd').enabled(!this.busy)
  }
}
