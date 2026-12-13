import { fileIo as fs } from '@kit.CoreFileKit';
import { Mistake, Paper, PaperItem } from '../model/Types';
import { Store } from '../data/Store';

/**
 * 组卷与导出。
 *
 * 试卷存"条目"而不是题目 id 数组：原题只记 id（出卷时读最新内容），
 * 变式存快照（变式不在错题本里，没有独立 id）。
 */

/** 把选中的错题变成试卷条目。 */
export function buildItems(selected: Mistake[], useSimilar: boolean): PaperItem[] {
  const items: PaperItem[] = [];
  for (const m of selected) {
    items.push({
      kind: 'mistake',
      mistakeId: m.id,
      question: '',
      answer: '',
      steps: []
    });
    if (useSimilar && m.similar.length > 0) {
      for (const s of m.similar) {
        items.push({
          kind: 'similar',
          mistakeId: m.id,
          question: s.question,
          answer: s.answer,
          steps: []
        });
      }
    }
  }
  return items;
}

/** 按条目取当前内容：原题实时读，变式用快照。 */
export function itemQuestion(it: PaperItem): string {
  if (it.kind === 'mistake') {
    const m = Store.instance.findMistake(it.mistakeId);
    return m === null ? '（这道错题已被删除）' : m.question;
  }
  return it.question;
}

export function itemAnswer(it: PaperItem): string {
  if (it.kind === 'mistake') {
    const m = Store.instance.findMistake(it.mistakeId);
    return m === null ? '' : m.answer;
  }
  return it.answer;
}

/** 试卷标题：按日期起名，同一天多张也不会撞（id 唯一）。 */
export function makeTitle(): string {
  const d = new Date();
  const mm = (d.getMonth() + 1).toString().padStart(2, '0');
  const dd = d.getDate().toString().padStart(2, '0');
  const hh = d.getHours().toString().padStart(2, '0');
  const mi = d.getMinutes().toString().padStart(2, '0');
  return mm + '月' + dd + '日 ' + hh + ':' + mi + ' 练习卷';
}

function esc(s: string): string {
  return s.replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/\n/g, '<br/>');
}

/** 备份文件的形状。 */
interface BackupPayload {
  version: number;
  exportedAt: number;
  mistakes: Mistake[];
  papers: Paper[];
}

/** 渲染成可直接打印的 A4 HTML。 */
export function renderHtml(paper: Paper, withAnswer: boolean): string {
  const rows: string[] = [];
  let n = 0;
  for (const it of paper.items) {
    n++;
    const q = itemQuestion(it);
    rows.push('<div class="q"><div class="no">' + n + '.</div><div class="body">' + esc(q) + '</div></div>');
    rows.push('<div class="blank"></div>');
    if (withAnswer) {
      const a = itemAnswer(it);
      if (a) {
        rows.push('<div class="ans">答案：' + esc(a) + '</div>');
      }
    }
  }
  const head: string =
    '<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8"/>' +
    '<title>' + esc(paper.title) + '</title><style>' +
    '@page{size:A4;margin:18mm 16mm}' +
    'body{font-family:"HarmonyOS Sans SC","PingFang SC",sans-serif;font-size:12pt;line-height:1.9;color:#111}' +
    'h1{font-size:16pt;margin:0 0 4mm}' +
    '.meta{font-size:9pt;color:#666;margin-bottom:6mm}' +
    '.q{display:flex;gap:2mm;page-break-inside:avoid}' +
    '.no{min-width:6mm;font-weight:600}' +
    '.body{white-space:pre-wrap}' +
    '.blank{height:26mm;border-bottom:1px dashed #ddd;margin:0 0 3mm}' +
    '.ans{color:#0f766e;font-size:10pt;margin:0 0 3mm}' +
    '</style></head><body>';
  const foot: string = '</body></html>';
  return head + '<h1>' + esc(paper.title) + '</h1>' +
    '<div class="meta">共 ' + paper.items.length + ' 题' +
    (withAnswer ? ' · 含答案' : ' · 空白卷') + '</div>' + rows.join('') + foot;
}

function writeFile(dir: string, name: string, content: string): string {
  const path: string = dir + '/' + name;
  try {
    fs.unlinkSync(path);
  } catch (e) {
    // 不存在就无所谓
  }
  const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
  try {
    fs.writeSync(file.fd, content);
  } finally {
    fs.closeSync(file);
  }
  return path;
}

/** 导出试卷 HTML，返回文件路径（在应用沙箱 exports 目录）。 */
export function exportPaper(paper: Paper, withAnswer: boolean): string {
  const dir: string = Store.instance.exportDir();
  return writeFile(dir, paper.id + (withAnswer ? '-answer' : '-blank') + '.html', renderHtml(paper, withAnswer));
}

/** 导出全部数据为 JSON，方便自己备份或换机。 */
export function exportBackup(): string {
  const dir: string = Store.instance.exportDir();
  const payload: BackupPayload = {
    version: 1,
    exportedAt: Date.now(),
    mistakes: Store.instance.mistakes,
    papers: Store.instance.papers
  };
  const d = new Date();
  const stamp: string = d.getFullYear().toString() + (d.getMonth() + 1).toString().padStart(2, '0') +
    d.getDate().toString().padStart(2, '0') + '_' + d.getHours().toString().padStart(2, '0') +
    d.getMinutes().toString().padStart(2, '0');
  return writeFile(dir, 'cuoti-backup-' + stamp + '.json', JSON.stringify(payload));
}

/** 备份内容的纯文本，方便直接复制出去（应用沙箱不一定方便取文件）。 */
export function backupText(): string {
  const payload: BackupPayload = {
    version: 1,
    exportedAt: Date.now(),
    mistakes: Store.instance.mistakes,
    papers: Store.instance.papers
  };
  return JSON.stringify(payload);
}
