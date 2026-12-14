/* =====================================================================
   本机版数据通道（替换 NAS 版的 cloud.js）

   —— 没有服务器。错题、试卷、照片全部存在这台设备的 IndexedDB（见 db.js），
      本文件只负责补齐 store.js 期望的 window.Cuoti 形状：
        auth / db / llm
   —— localOnly: true 让 store.js 的 NAS 同步直接跳过（见 store.js 里那一行判断）。
   —— AI 解析 / 识题改成：用户自己在「我的 → AI 接口设置」里填一个
      OpenAI 兼容接口（base、key、模型），页面直接请求它。
      在鸿蒙壳里请求走原生桥 cuotiNative.post（没有 CORS 限制）；
      在普通浏览器里退回 fetch。
   ===================================================================== */
(function () {
  const LOCAL_USER = { id: 'local', name: '本机' };

  const auth = {
    getSession: () => Promise.resolve({ data: { user: LOCAL_USER } }),
    restoreAuth: () => Promise.resolve({ session: { user: LOCAL_USER } }),
    signOut: () => Promise.resolve({ error: null })
  };

  /* 本机版没有云端。sync 在 localOnly 下不会调用这些方法，留着只为形状一致。 */
  const NO_CLOUD = { data: null, error: { message: '本机版没有云端同步' } };
  const db = {
    listMistakes: () => Promise.resolve(NO_CLOUD),
    createMistake: () => Promise.resolve(NO_CLOUD),
    updateMistake: () => Promise.resolve(NO_CLOUD),
    deleteMistake: () => Promise.resolve(NO_CLOUD),
    listPapers: () => Promise.resolve(NO_CLOUD),
    savePaper: () => Promise.resolve(NO_CLOUD),
    updatePaper: () => Promise.resolve(NO_CLOUD),
    deletePaper: () => Promise.resolve(NO_CLOUD),

    health: async () => ({
      data: {
        ok: true,
        local: true,
        build: '本机版',
        data_dir: '本机 IndexedDB',
        photos: 0,
        web_ok: true,
        web_problems: []
      },
      error: null
    })
  };

  /* =================== AI：用户自备的 OpenAI 兼容接口 =================== */

  const CFG_KEY = 'cuoti.ai.config';

  function getConfig() {
    try {
      return JSON.parse(localStorage.getItem(CFG_KEY) || '{}') || {};
    } catch (e) {
      return {};
    }
  }

  function setConfig(cfg) {
    localStorage.setItem(CFG_KEY, JSON.stringify(cfg || {}));
  }

  function aiReady() {
    const c = getConfig();
    return !!(c.baseUrl && c.apiKey && c.chatModel);
  }

  function toChatUrl(base) {
    let b = String(base || '').trim().replace(/\/+$/, '');
    if (/\/chat\/completions$/.test(b)) return b;
    return b + '/chat/completions';
  }

  /* 发一次 POST，返回 { status, text }。鸿蒙壳里走原生桥（绕开 CORS）。 */
  async function httpPost(url, headers, bodyText, timeoutMs) {
    const native = window.cuotiNative;
    if (native && typeof native.post === 'function') {
      const raw = await native.post(url, JSON.stringify(headers), bodyText);
      let r;
      try { r = JSON.parse(raw); } catch (e) { throw new Error('原生桥返回无法解析：' + String(raw).slice(0, 120)); }
      if (r.error) throw new Error(r.error);
      return { status: r.status, text: r.body || '' };
    }
    const ctl = new AbortController();
    const timer = setTimeout(() => ctl.abort(), timeoutMs || 180000);
    try {
      const res = await fetch(url, { method: 'POST', headers: headers, body: bodyText, signal: ctl.signal });
      return { status: res.status, text: await res.text() };
    } catch (e) {
      if (e && e.name === 'AbortError') throw new Error('AI 请求超时，请重试');
      throw new Error('请求 AI 接口失败（如果是跨域被拦，请在鸿蒙 App 里用）：' + ((e && e.message) || e));
    } finally {
      clearTimeout(timer);
    }
  }

  async function chat(messages, model, timeoutMs) {
    const cfg = getConfig();
    if (!cfg.baseUrl || !cfg.apiKey) {
      throw new Error('还没配置 AI 接口：到「我的 → AI 接口设置」里填接口地址和 Key');
    }
    if (!model) {
      throw new Error('还没配置模型名：到「我的 → AI 接口设置」里填');
    }
    const body = JSON.stringify({ model: model, messages: messages, temperature: 0.4, stream: false });
    const r = await httpPost(toChatUrl(cfg.baseUrl), {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + cfg.apiKey
    }, body, timeoutMs);
    if (r.status !== 200) {
      throw new Error('AI 接口返回 ' + r.status + '：' + String(r.text || '').slice(0, 300));
    }
    let j;
    try { j = JSON.parse(r.text); } catch (e) { throw new Error('AI 接口返回的不是 JSON：' + String(r.text).slice(0, 200)); }
    if (j && j.error) throw new Error('AI 报错：' + (j.error.message || JSON.stringify(j.error)));
    const ch = j && j.choices && j.choices[0];
    const content = ch && ch.message && ch.message.content;
    if (!content) throw new Error('AI 没有返回内容');
    return content;
  }

  /* ---------- 图片压缩 / 识题（与原 NAS 版同一套，只是请求目标换了） ---------- */

  const OCR_PROMPT = [
    '请从这张照片中提取所有题目。',
    '只提取题目本身：不要提取学生的解答过程、不要提取老师的红笔批改和批注、不要自己解题。',
    '严格只输出 JSON：{"subject":"科目","items":[{"no":"题号","text":"题干原文"}]}',
    '科目只能从 数学、物理、英语、化学、其他 里选一个。',
    '数学符号原样保留：平方写 ²、角写 ∠、度写 °、不等号写 ≥ ≤，分数写成 3/4 形式。',
    '看不清的字用 □ 代替，绝对不要猜测或补全照片里没有的内容。'
  ].join('\n');

  function shrink(file, maxEdge, quality) {
    return new Promise((resolve, reject) => {
      const MAX = maxEdge || 1400, Q = quality || 0.72;
      const url = URL.createObjectURL(file);
      const img = new Image();
      img.onload = () => {
        let w = img.naturalWidth, h = img.naturalHeight;
        const scale = Math.min(1, MAX / Math.max(w, h));
        w = Math.max(1, Math.round(w * scale));
        h = Math.max(1, Math.round(h * scale));
        const cv = document.createElement('canvas');
        cv.width = w; cv.height = h;
        const ctx = cv.getContext('2d');
        ctx.fillStyle = '#fff';
        ctx.fillRect(0, 0, w, h);
        ctx.drawImage(img, 0, 0, w, h);
        URL.revokeObjectURL(url);
        cv.toBlob((b) => (b ? resolve(b) : reject(new Error('图片处理失败'))), 'image/jpeg', Q);
      };
      img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('图片无法读取')); };
      img.src = url;
    });
  }

  function toDataURL(blob) {
    return new Promise((resolve, reject) => {
      const fr = new FileReader();
      fr.onload = () => resolve(fr.result);
      fr.onerror = () => reject(new Error('图片读取失败'));
      fr.readAsDataURL(blob);
    });
  }

  /* 剥掉 ```json 包裹并解析；模型偶尔会带解释文字，取最外层 {...} */
  function parseOcrJSON(raw) {
    let t = String(raw || '').trim();
    t = t.replace(/^```(?:json)?\s*/i, '').replace(/```\s*$/, '').trim();
    const a = t.indexOf('{'), b = t.lastIndexOf('}');
    if (a >= 0 && b > a) t = t.slice(a, b + 1);
    const o = JSON.parse(t);
    const items = (o.items || []).map((it) => ({
      no: String(it.no == null ? '' : it.no).trim(),
      text: String(it.text == null ? '' : it.text).trim()
    })).filter((it) => it.text.length > 1);
    const subject = ['数学', '物理', '英语', '化学', '其他'].indexOf(o.subject) >= 0 ? o.subject : '其他';
    return { subject, items };
  }

  /* ---------- AI 解析 ---------- */

  function analyzeBody(items) {
    const list = items.map((it, i) =>
      `【第${i + 1}题】科目：${it.subject}\n题目：${it.content || it.title}`
    ).join('\n\n');

    const system = [
      '你是一位耐心严谨的中学理科助教，服务对象是学生与家长。',
      '严格按用户要求的 JSON 结构输出，不要输出多余文字。',
      '解析分步书写，每步标注易错点；相似题必须换数字/换情境，保持同一知识点与相近难度。',
      '涉及图片无法查看时，只依据文字部分作答，不要编造题目内容。'
    ].join('');

    const user = [
      '请对下面这些错题逐题完成四件事：分步解析、给出答案、归纳知识点、生成 2 道相似题。',
      '只输出 JSON，格式：',
      '{"results":[{"index":1,"analysis":"分步解析，用①②③分步","answer":"最终答案","knowledge":["知识点1","知识点2"],"similar":[{"question":"相似题1题干","answer":"相似题1答案"},{"question":"相似题2题干","answer":"相似题2答案"}]}]}',
      '',
      list
    ].join('\n');

    return [
      { role: 'system', content: system },
      { role: 'user', content: user }
    ];
  }

  const llm = {
    getModel: () => {
      const c = getConfig();
      return Promise.resolve({ id: 'local', name: c.chatModel || '未配置' });
    },
    getConfig: getConfig,
    setConfig: setConfig,
    ready: aiReady,

    ocrPhoto: async function (file, onStep) {
      const cfg = getConfig();
      if (!cfg.visionModel) {
        throw new Error('识题需要视觉模型：到「我的 → AI 接口设置」里填一个视觉模型名');
      }
      const blob = await shrink(file, 1400, 0.72);
      const dataUrl = await toDataURL(blob);
      if (onStep) onStep({ model: cfg.visionModel, attempt: 1, bytes: blob.size });
      const text = await chat([
        {
          role: 'user',
          content: [
            { type: 'text', text: OCR_PROMPT },
            { type: 'image_url', image_url: { url: dataUrl } }
          ]
        }
      ], cfg.visionModel, 120000);
      const r = parseOcrJSON(text);
      if (!r.items.length) {
        const e = new Error('没在照片里找到题目');
        e.code = 'no_items';
        throw e;
      }
      return { subject: r.subject, items: r.items, model: cfg.visionModel, bytes: blob.size };
    },

    analyzeMistakes: async function (items, onProgress) {
      const cfg = getConfig();
      const budget = Math.max(150000, items.length * 90000);
      const answer = await chat(analyzeBody(items), cfg.chatModel, budget);
      if (onProgress) onProgress(answer);
      let parsed;
      try {
        parsed = JSON.parse(answer);
      } catch (e) {
        const t = new Error('AI 返回的内容无法解析，请重试');
        t.code = 'parse_failed';
        t.raw = answer;
        throw t;
      }
      if (!parsed || !Array.isArray(parsed.results)) {
        const t = new Error('AI 返回结构不符合预期，请重试');
        t.code = 'bad_shape';
        t.raw = answer;
        throw t;
      }
      return parsed.results;
    }
  };

  window.Cuoti = { cloud: null, auth, db, llm, localOnly: true };
})();
