import { http } from '@kit.NetworkKit';
import { AiConfig, ParsedMistake, SimilarQuestion } from '../model/Types';

/* ---------- 请求体：OpenAI 兼容的 /chat/completions ---------- */

interface ChatMessage {
  role: string;
  content: string;
}

interface ImageUrl {
  url: string;
}

interface ContentPart {
  type: string;
  text?: string;
  image_url?: ImageUrl;
}

interface VisionMessage {
  role: string;
  content: ContentPart[];
}

interface ChatBody {
  model: string;
  messages: ChatMessage[];
  temperature: number;
}

interface VisionBody {
  model: string;
  messages: VisionMessage[];
  temperature: number;
}

/* ---------- 响应体：只取要用的字段 ---------- */

interface RespMessage {
  content: string;
}

interface RespChoice {
  message: RespMessage;
}

interface ChatResponse {
  choices: RespChoice[];
  error?: RespError;
}

interface RespError {
  message: string;
}

/** AI 没配置时抛这个，界面据此提示"去设置里填"。 */
export class AiNotConfigured extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'AiNotConfigured';
  }
}

function endpoint(cfg: AiConfig): string {
  let base = cfg.baseUrl.trim();
  if (base.endsWith('/')) {
    base = base.slice(0, base.length - 1);
  }
  // 允许用户只填到 /v1，也允许直接贴完整的 /chat/completions
  if (base.endsWith('/chat/completions')) {
    return base;
  }
  return base + '/chat/completions';
}

async function post(cfg: AiConfig, bodyJson: string): Promise<string> {
  if (!cfg.baseUrl || !cfg.apiKey) {
    throw new AiNotConfigured('还没配 AI 通道：到「我的 → AI 解析」里填上接口地址和 key。');
  }
  const req = http.createHttp();
  try {
    const res = await req.request(endpoint(cfg), {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + cfg.apiKey
      },
      extraData: bodyJson,
      connectTimeout: 30000,
      readTimeout: 180000
    });
    const text: string = typeof res.result === 'string' ? res.result as string : '';
    if (res.responseCode !== 200) {
      throw new Error('AI 接口返回 ' + res.responseCode + '：' + text.slice(0, 300));
    }
    return text;
  } finally {
    req.destroy();
  }
}

function firstContent(raw: string): string {
  try {
    const parsed = JSON.parse(raw) as ChatResponse;
    const err = parsed.error;
    if (err !== undefined && err !== null) {
      throw new Error('AI 报错：' + err.message);
    }
    const choices = parsed.choices;
    if (choices === null || choices === undefined || choices.length === 0) {
      throw new Error('AI 没有返回内容');
    }
    return choices[0].message.content;
  } catch (e) {
    if (e instanceof Error && e.message.startsWith('AI ')) {
      throw e;
    }
    throw new Error('AI 返回的不是合法 JSON：' + raw.slice(0, 200));
  }
}

/** 从模型输出里抠出 JSON 对象：允许它包着 ```json 或前后有废话。 */
function extractJson(text: string): string {
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end <= start) {
    return '';
  }
  return text.slice(start, end + 1);
}

const ANALYZE_PROMPT: string =
  '你是一位耐心的中小学老师，正在帮学生整理错题。\n' +
  '请解析下面这道题，只输出一个 JSON 对象，不要 markdown 代码块、不要解释。\n' +
  'JSON 结构：{"steps":["第一步"],"answer":"最终答案","knowledge":["知识点"],' +
  '"similar":[{"question":"同型新题","answer":"答案"}]}\n' +
  '要求：steps 3~6 步，每步一句话；similar 给 2 道同型题，难度不变，只换数字或情境。\n\n';

/** 解析一道错题。 */
export async function analyze(cfg: AiConfig, subject: string, question: string): Promise<ParsedMistake> {
  if (!question.trim()) {
    throw new Error('这道题还没有题干');
  }
  const body: ChatBody = {
    model: cfg.chatModel,
    messages: [
      { role: 'system', content: '你只输出合法的 JSON，不加任何前后缀。' },
      { role: 'user', content: ANALYZE_PROMPT + '科目：' + subject + '\n题目：\n' + question }
    ],
    temperature: 0.4
  };
  const raw = await post(cfg, JSON.stringify(body));
  const content = firstContent(raw);
  const json = extractJson(content);
  if (!json) {
    throw new Error('AI 没有按 JSON 返回：' + content.slice(0, 200));
  }

  const out: ParsedMistake = { steps: [], answer: '', knowledge: [], similar: [] };
  try {
    const obj = JSON.parse(json) as ParsedMistake;
    out.steps = obj.steps === null || obj.steps === undefined ? [] : obj.steps;
    out.answer = obj.answer === null || obj.answer === undefined ? '' : obj.answer;
    out.knowledge = obj.knowledge === null || obj.knowledge === undefined ? [] : obj.knowledge;
    const sims: SimilarQuestion[] = [];
    if (obj.similar !== null && obj.similar !== undefined) {
      for (const s of obj.similar) {
        sims.push({ question: s.question, answer: s.answer });
      }
    }
    out.similar = sims;
  } catch (e) {
    throw new Error('AI 返回的 JSON 读不懂：' + json.slice(0, 200));
  }
  if (out.steps.length === 0 && !out.answer) {
    throw new Error('AI 返回了空解析，换个模型或再试一次');
  }
  return out;
}

const OCR_PROMPT: string =
  '请把图片里的题目原样转成文字，保留公式、上下标和题号，只输出题目文字本身，' +
  '不要解答、不要加任何说明。如果图片里有多道题，用空行分隔。';

/**
 * 识题：把照片转成文字。需要视觉模型（设置里单独填）。
 * @param imageBase64 不带 data: 前缀的 base64
 */
export async function ocr(cfg: AiConfig, imageBase64: string): Promise<string> {
  if (!cfg.visionModel) {
    throw new AiNotConfigured('识题需要视觉模型：到「我的 → AI 解析」里填一个视觉模型名。');
  }
  const body: VisionBody = {
    model: cfg.visionModel,
    messages: [
      {
        role: 'user',
        content: [
          { type: 'text', text: OCR_PROMPT },
          { type: 'image_url', image_url: { url: 'data:image/jpeg;base64,' + imageBase64 } }
        ]
      }
    ],
    temperature: 0.2
  };
  const raw = await post(cfg, JSON.stringify(body));
  const text = firstContent(raw).trim();
  if (!text) {
    throw new Error('识别结果为空，换张清楚点的照片试试');
  }
  return text;
}
