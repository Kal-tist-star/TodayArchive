import { Notebook, Diary } from './Notebook'

// Text-only export: never include privateEntries, trash, memories, API keys,
// attachment identifiers or other internal data. No network or file access here.
function literal(value: string): string {
  // Escape common HTML/Markdown delimiters; rendering and automatic links
  // depend on the selected viewer. Preserve the user's readable wording.
  return value.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/[\\`*_{}\[\]()#+.!|]/g, '\\$&')
}

export function publicArchiveMarkdown(book: Notebook): string {
  const records: Diary[] = book.diaries.slice().sort((a: Diary, b: Diary): number =>
    (a.date + a.time + a.id).localeCompare(b.date + b.time + b.id))
  const lines: string[] = ['# 今日已存档 · 公开记录', '', '公开文字记录：' + records.length.toString() + ' 篇',
    '', '此文件未加密。不包含私密档案、图片、聊天、草稿、回收站或账号密钥；不能用于整库恢复。', '']
  for (const record of records) {
    lines.push('## ' + literal(record.title.replace(/\r?\n/g, ' ')), '',
      literal(record.date + ' ' + record.time + ' · ' + record.mood + ' · ' + record.weather), '',
      literal(record.body), '', '标签：' + literal(record.tags), '', '---', '')
  }
  return lines.join('\n')
}
