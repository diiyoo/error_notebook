/**
 * 领域模型。
 *
 * 这个版本没有任何服务端：所有字段都直接落在手机本地的关系型数据库里，
 * 照片落在应用沙箱的 filesDir/photos 下，数据库里只存相对文件名。
 */

/** 一道变式题：题干 + 答案。组卷时作为快照存进试卷，原题改了也不影响已出的卷子。 */
export interface SimilarQuestion {
  question: string;
  answer: string;
}

/** 一道错题。 */
export interface Mistake {
  id: string;
  /** 科目，取值见 SUBJECTS */
  subject: string;
  /** 自定义标签，逗号分隔 */
  tag: string;
  question: string;
  answer: string;
  /** 分步解答，一步一条 */
  steps: string[];
  /** 知识点 */
  knowledge: string[];
  /** 相似变式 */
  similar: SimilarQuestion[];
  /** 沙箱内的照片文件绝对路径；没有照片时为空串 */
  photoPath: string;
  createdAt: number;
  updatedAt: number;
}

/** 试卷里的一项：要么引用原题（实时读最新内容），要么是变式快照。 */
export interface PaperItem {
  /** 'mistake' | 'similar' */
  kind: string;
  /** 原题 id；变式为空串 */
  mistakeId: string;
  question: string;
  answer: string;
  steps: string[];
}

/** 一张试卷。 */
export interface Paper {
  id: string;
  title: string;
  items: PaperItem[];
  createdAt: number;
}

/** AI 通道配置，由用户自己填。 */
export interface AiConfig {
  /** OpenAI 兼容的 base，例如 https://api.deepseek.com/v1 ；留空表示不接 AI */
  baseUrl: string;
  apiKey: string;
  /** 文本模型 */
  chatModel: string;
  /** 视觉模型（识题用），没有就留空，识题功能会提示 */
  visionModel: string;
}

/** AI 解析出来的结构化结果。 */
export interface ParsedMistake {
  steps: string[];
  answer: string;
  knowledge: string[];
  similar: SimilarQuestion[];
}

/** 科目表。第一项是默认值。 */
export const SUBJECTS: string[] = [
  '数学', '语文', '英语', '物理', '化学', '生物', '历史', '地理', '政治', '其他'
];

/** 空配置。 */
export function emptyAiConfig(): AiConfig {
  return { baseUrl: '', apiKey: '', chatModel: 'deepseek-chat', visionModel: '' };
}
