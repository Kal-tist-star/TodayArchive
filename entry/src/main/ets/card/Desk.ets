@Entry
@Component
struct Desk {
  @LocalStorageProp('progressText') progressText: string = '今日已存档'
  @LocalStorageProp('chain') chain: string = '记录此刻'
  @LocalStorageProp('moodIndex') moodIndex: number = 0

  build() {
    Column({ space: 5 }) {
      Stack() {
        Image($rawfile('expressions.webp')).width(176).height(132).objectFit(ImageFit.Fill)
          .position({ x: -(this.moodIndex % 4) * 44, y: -Math.floor(this.moodIndex / 4) * 44 })
      }.width(44).height(44).clip(true).borderRadius(22)
      Text(this.progressText).fontSize(14).fontColor('#4e3422').fontWeight(FontWeight.Bold)
      Text(this.chain).fontSize(11).fontColor('#725136')
      Text('＋ 记录此刻').fontSize(13).fontColor('#fff9e8').backgroundColor('#68774a')
        .padding({ top: 5, bottom: 5, left: 12, right: 12 }).borderRadius(10)
    }.height('100%').width('100%').justifyContent(FlexAlign.Center).backgroundColor('#f9ecd4')
      .onClick(() => {
        postCardAction(this, {
          action: 'router', abilityName: 'EntryAbility', params: { deskWrite: 'yes' }
        })
      })
  }
}