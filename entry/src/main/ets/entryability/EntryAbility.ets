import { UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { archiveVault } from '../privacy/ArchiveVault';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want): void {
    AppStorage.setOrCreate('deskWrite', want.parameters?.['deskWrite'] === 'yes')
  }

  onNewWant(want: Want): void {
    if (want.parameters?.['deskWrite'] === 'yes') {
      AppStorage.setOrCreate('deskWrite', true)
    }
  }

  onBackground(): void {
    archiveVault.lock();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (error) => {
      if (error.code) {
        console.error('今日已存档：无法加载首页，错误码 ' + error.code);
      }
    });
  }
}
