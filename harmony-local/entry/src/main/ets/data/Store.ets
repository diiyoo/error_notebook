import { relationalStore } from '@kit.ArkData';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AiConfig, emptyAiConfig, Mistake, Paper, PaperItem, SimilarQuestion } from '../model/Types';

const DB_NAME: string = 'cuoti.db';
const PREFS_NAME: string = 'cuoti_settings';

const CREATE_MISTAKES: string =
  'CREATE TABLE IF NOT EXISTS mistakes (' +
  'id TEXT PRIMARY KEY, subject TEXT, tag TEXT, question TEXT, answer TEXT, ' +
  'steps TEXT, knowledge TEXT, similar TEXT, photoPath TEXT, ' +
  'createdAt INTEGER, updatedAt INTEGER)';

const CREATE_PAPERS: string =
  'CREATE TABLE IF NOT EXISTS papers (' +
  'id TEXT PRIMARY KEY, title TEXT, items TEXT, createdAt INTEGER)';

/* ---------- JSON 字段的读法：坏数据退回空数组，不让整页崩掉 ---------- */

function parseStrings(raw: string): string[] {
  const out: string[] = [];
  if (!raw) {
    return out;
  }
  try {
    const arr = JSON.parse(raw) as string[];
    if (arr !== null && arr !== undefined) {
      for (const s of arr) {
        out.push(s);
      }
    }
  } catch (e) {
    // 忽略，返回已收集的部分
  }
  return out;
}

function parseSimilar(raw: string): SimilarQuestion[] {
  const out: SimilarQuestion[] = [];
  if (!raw) {
    return out;
  }
  try {
    const arr = JSON.parse(raw) as SimilarQuestion[];
    if (arr !== null && arr !== undefined) {
      for (const s of arr) {
        out.push({ question: s.question, answer: s.answer });
      }
    }
  } catch (e) {
    // 忽略
  }
  return out;
}

function parseItems(raw: string): PaperItem[] {
  const out: PaperItem[] = [];
  if (!raw) {
    return out;
  }
  try {
    const arr = JSON.parse(raw) as PaperItem[];
    if (arr !== null && arr !== undefined) {
      for (const it of arr) {
        out.push({
          kind: it.kind,
          mistakeId: it.mistakeId,
          question: it.question,
          answer: it.answer,
          steps: it.steps === null || it.steps === undefined ? [] : it.steps
        });
      }
    }
  } catch (e) {
    // 忽略
  }
  return out;
}

/**
 * 本地存储中枢。
 *
 * - 错题与试卷进关系型数据库（SQLite，应用沙箱内）
 * - 照片是文件，库表只记路径
 * - AI 配置进 preferences
 * - 任何写操作完成后通知页面刷新
 */
export class Store {
  static readonly instance: Store = new Store();

  private rdb: relationalStore.RdbStore | null = null;
  private prefs: preferences.Preferences | null = null;
  private ctx: common.UIAbilityContext | null = null;
  private listeners: Array<() => void> = [];

  mistakes: Mistake[] = [];
  papers: Paper[] = [];

  /** 应用启动时调一次。 */
  async init(ctx: common.UIAbilityContext): Promise<void> {
    if (this.rdb !== null) {
      return;
    }
    this.ctx = ctx;
    const config: relationalStore.StoreConfig = {
      name: DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    this.rdb = await relationalStore.getRdbStore(ctx, config);
    await this.rdb.executeSql(CREATE_MISTAKES);
    await this.rdb.executeSql(CREATE_PAPERS);
    this.prefs = await preferences.getPreferences(ctx, PREFS_NAME);
    await this.reload();
  }

  /** 页面订阅数据变化；返回取消订阅的函数。 */
  onChange(cb: () => void): () => void {
    this.listeners.push(cb);
    return () => {
      const i = this.listeners.indexOf(cb);
      if (i >= 0) {
        this.listeners.splice(i, 1);
      }
    };
  }

  private emit(): void {
    for (const cb of this.listeners) {
      cb();
    }
  }

  /** 从数据库重新读一遍，并通知界面。 */
  async reload(): Promise<void> {
    if (this.rdb === null) {
      return;
    }
    const list: Mistake[] = [];
    const rs = await this.rdb.querySql('SELECT * FROM mistakes ORDER BY updatedAt DESC');
    while (rs.goToNextRow()) {
      const m: Mistake = {
        id: rs.getString(rs.getColumnIndex('id')),
        subject: rs.getString(rs.getColumnIndex('subject')),
        tag: rs.getString(rs.getColumnIndex('tag')),
        question: rs.getString(rs.getColumnIndex('question')),
        answer: rs.getString(rs.getColumnIndex('answer')),
        steps: parseStrings(rs.getString(rs.getColumnIndex('steps'))),
        knowledge: parseStrings(rs.getString(rs.getColumnIndex('knowledge'))),
        similar: parseSimilar(rs.getString(rs.getColumnIndex('similar'))),
        photoPath: rs.getString(rs.getColumnIndex('photoPath')),
        createdAt: rs.getLong(rs.getColumnIndex('createdAt')),
        updatedAt: rs.getLong(rs.getColumnIndex('updatedAt'))
      };
      list.push(m);
    }
    rs.close();
    this.mistakes = list;

    const plist: Paper[] = [];
    const prs = await this.rdb.querySql('SELECT * FROM papers ORDER BY createdAt DESC');
    while (prs.goToNextRow()) {
      const p: Paper = {
        id: prs.getString(prs.getColumnIndex('id')),
        title: prs.getString(prs.getColumnIndex('title')),
        items: parseItems(prs.getString(prs.getColumnIndex('items'))),
        createdAt: prs.getLong(prs.getColumnIndex('createdAt'))
      };
      plist.push(p);
    }
    prs.close();
    this.papers = plist;
    this.emit();
  }

  newId(prefix: string): string {
    const raw = util.generateRandomUUID(true).replace(/-/g, '');
    return prefix + '_' + raw.slice(0, 12);
  }

  /** 新增或更新一道错题。 */
  async saveMistake(m: Mistake): Promise<void> {
    if (this.rdb === null) {
      return;
    }
    m.updatedAt = Date.now();
    const args: Array<relationalStore.ValueType> = [
      m.id, m.subject, m.tag, m.question, m.answer,
      JSON.stringify(m.steps), JSON.stringify(m.knowledge), JSON.stringify(m.similar),
      m.photoPath, m.createdAt, m.updatedAt
    ];
    await this.rdb.executeSql(
      'INSERT OR REPLACE INTO mistakes ' +
      '(id,subject,tag,question,answer,steps,knowledge,similar,photoPath,createdAt,updatedAt) ' +
      'VALUES (?,?,?,?,?,?,?,?,?,?,?)',
      args
    );
    await this.reload();
  }

  /** 删除一道错题，连带删掉它的照片文件。 */
  async removeMistake(id: string): Promise<void> {
    if (this.rdb === null) {
      return;
    }
    const target = this.findMistake(id);
    if (target !== null && target.photoPath) {
      try {
        fs.unlinkSync(target.photoPath);
      } catch (e) {
        // 文件可能已经被清掉，忽略
      }
    }
    await this.rdb.executeSql('DELETE FROM mistakes WHERE id=?', [id]);
    await this.reload();
  }

  findMistake(id: string): Mistake | null {
    for (const m of this.mistakes) {
      if (m.id === id) {
        return m;
      }
    }
    return null;
  }

  async savePaper(p: Paper): Promise<void> {
    if (this.rdb === null) {
      return;
    }
    const args: Array<relationalStore.ValueType> = [p.id, p.title, JSON.stringify(p.items), p.createdAt];
    await this.rdb.executeSql(
      'INSERT OR REPLACE INTO papers (id,title,items,createdAt) VALUES (?,?,?,?)',
      args
    );
    await this.reload();
  }

  async removePaper(id: string): Promise<void> {
    if (this.rdb === null) {
      return;
    }
    await this.rdb.executeSql('DELETE FROM papers WHERE id=?', [id]);
    await this.reload();
  }

  /** 照片目录（应用沙箱内），首次调用时创建。 */
  photoDir(): string {
    const base: string = this.ctx === null ? '' : this.ctx.filesDir;
    const dir: string = base + '/photos';
    try {
      // 注意：鸿蒙的 accessSync 返回 boolean，不存在时并不抛异常。
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
    } catch (e) {
      // 并发创建时可能已存在
    }
    return dir;
  }

  /** 导出目录（应用沙箱内）。 */
  exportDir(): string {
    const base: string = this.ctx === null ? '' : this.ctx.filesDir;
    const dir: string = base + '/exports';
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
    } catch (e) {
      // 已存在
    }
    return dir;
  }

  async loadAiConfig(): Promise<AiConfig> {
    if (this.prefs === null) {
      return emptyAiConfig();
    }
    const cfg = emptyAiConfig();
    cfg.baseUrl = await this.prefs.get('ai.baseUrl', '') as string;
    cfg.apiKey = await this.prefs.get('ai.apiKey', '') as string;
    cfg.chatModel = await this.prefs.get('ai.chatModel', 'deepseek-chat') as string;
    cfg.visionModel = await this.prefs.get('ai.visionModel', '') as string;
    return cfg;
  }

  async saveAiConfig(cfg: AiConfig): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    await this.prefs.put('ai.baseUrl', cfg.baseUrl.trim());
    await this.prefs.put('ai.apiKey', cfg.apiKey.trim());
    await this.prefs.put('ai.chatModel', cfg.chatModel.trim());
    await this.prefs.put('ai.visionModel', cfg.visionModel.trim());
    await this.prefs.flush();
  }
}
