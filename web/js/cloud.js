/* =====================================================================
   NAS 版数据通道
   —— 与云端版保持完全相同的对外形状（auth / db / llm），
      但数据落在自己 NAS 的 SQLite，AI 由 NAS 后端转发平台通道。
   —— 之所以不在浏览器里直连平台：平台只放行发布域名，局域网 IP 会被
      CORS 预检拦掉（已实测）。服务端发请求没有同源限制。
   ===================================================================== */
(function () {
  /* NAS 是内网单机部署，没有多用户概念。固定一个本地身份，
     让上层「已登录 / 可同步」的判断照旧成立。 */
  const NAS_USER = { id: 'nas', name: 'NAS 本机' };

  function err(msg) {
    return { data: null, error: { message: msg } };
  }

  /* 后端用 JSON 说明失败原因时，把它原样带给用户，别只报状态码 */
  async function failText(res, label) {
    try {
      const j = await res.json();
      if (j && j.error) return j.error;
    } catch (e) { /* 非 JSON 响应，保留状态码 */ }
    return label + ' 返回 ' + res.status;
  }

  /* 统一的请求封装：网络异常也转成 {error}，不要抛出去打断同步流程 */
  async function req(path, body, opts) {
    const o = opts || {};
    try {
      const res = await fetch(path, body === undefined ? { method: 'GET' } : {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body)
      });
      if (!res.ok) {
        let msg = 'HTTP ' + res.status;
        try {
          const j = await res.json();
          if (j && j.error) msg = j.error;
        } catch (e) { /* 非 JSON 响应，保留状态码 */ }
        if (res.status === 404) msg = 'NAS 上的数据接口不存在（服务端版本过旧？）';
        return { data: null, error: { message: msg }, status: res.status };
      }
      return await res.json();
    } catch (e) {
      if (o.quiet) return { data: null, error: { message: (e && e.message) || '网络异常' } };
      return { data: null, error: { message: '连不上 NAS：' + ((e && e.message) || '网络异常') } };
    }
  }

  /* ---------- Auth：内网固定身份 ---------- */
  const auth = {
    getSession: () => Promise.resolve({ data: { user: NAS_USER } }),
    restoreAuth: () => Promise.resolve({ session: { user: NAS_USER } }),
    /* 没有登录态可退，留着是为了上层调用不用改分支 */
    signOut: () => Promise.resolve({ error: null }),
    isNas: true
  };

  /* ---------- Database ---------- */
  /* 列表类接口统一转成 {data, error}。
     这里必须严格校验：拿不到数组就报错，绝不能悄悄返回空数组——
     上层会用「云端有哪些行」做对账，空数组意味着"别的设备把它们都删了"，
     一次接口变形就会把本地数据清空（这个坑在云端版已经踩过一次）。 */
  async function stateReq(only) {
    const j = await req('/api/state?only=' + only);
    if (j.error) return j;
    if (!Array.isArray(j[only])) {
      return { data: null, error: { message: 'NAS 返回的数据结构异常（缺少 ' + only + ' 数组）' } };
    }
    return { data: j[only], error: null };
  }

  const db = {
    listMistakes: () => stateReq('mistakes'),
    createMistake: (row) => req('/api/mistakes', { row }),
    updateMistake: (id, patch) => req('/api/mistakes', { id, row: patch }),
    deleteMistake: (id) => req('/api/mistakes/delete', { id }),

    listPapers: () => stateReq('papers'),
    savePaper: (row) => req('/api/papers', { row }),
    updatePaper: (id, patch) => req('/api/papers', { id, row: patch }),
    deletePaper: (id) => req('/api/papers/delete', { id }),

    /* 健康检查是裸对象，包一层让它跟其它接口同形 */
    health: async () => {
      const j = await req('/api/health');
      if (j.error) return j;
      return { data: j, error: null };
    }
  };

  /* ---------- 图片识题 ---------- */
  const OCR_MODELS = ['hy3', 'glm-5.3-flash'];
  const OCR_TIMEOUT = 60000;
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

  async function askVision(model, dataUrl) {
    const ctl = new AbortController();
    const timer = setTimeout(() => ctl.abort(), OCR_TIMEOUT);
    try {
      const res = await fetch('/api/ocr', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ image: dataUrl, prompt: OCR_PROMPT, model }),
        signal: ctl.signal
      });
        if (!res.ok) throw new Error(await failText(res, '识别服务'));
      const j = await res.json();
      if (j && j.error) throw new Error(j.error);
      return (j && j.text) || '';
    } catch (e) {
      if (e.name === 'AbortError') {
        const t = new Error('识别超时');
        t.code = 'timeout';
        throw t;
      }
      throw e;
    } finally {
      clearTimeout(timer);
    }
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

  /* 读 NAS 后端转出来的 SSE 流（后端再往上游是平台的 SSE） */
  async function readSSE(res, onDelta, signal) {
    const reader = res.body.getReader();
    const dec = new TextDecoder();
    let buf = '', full = '';
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      buf += dec.decode(value, { stream: true });
      let cut;
      while ((cut = buf.indexOf('\n\n')) >= 0) {
        const block = buf.slice(0, cut);
        buf = buf.slice(cut + 2);
        for (const line of block.split('\n')) {
          if (!line.startsWith('data:')) continue;
          const payload = line.slice(5).trim();
          if (!payload || payload === '[DONE]') continue;
          try {
            const obj = JSON.parse(payload);
            const t = obj.delta || (obj.choices && obj.choices[0] &&
              obj.choices[0].delta && obj.choices[0].delta.content);
            if (t) { full += t; if (onDelta) onDelta(full); }
          } catch (e) { /* 半包或心跳，跳过 */ }
        }
      }
    }
    return full;
  }

  const llm = {
    getModel: () => Promise.resolve({ id: 'nas', name: '平台通道' }),

    ocrPhoto: async function (file, onStep) {
      const blob = await shrink(file, 1400, 0.72);
      const dataUrl = await toDataURL(blob);
      let lastErr = null;
      for (let i = 0; i < OCR_MODELS.length; i++) {
        if (onStep) onStep({ model: OCR_MODELS[i], attempt: i + 1, bytes: blob.size });
        try {
          const text = await askVision(OCR_MODELS[i], dataUrl);
          const r = parseOcrJSON(text);
          if (!r.items.length) {
            const e = new Error('没在照片里找到题目');
            e.code = 'no_items';
            throw e;
          }
          return { subject: r.subject, items: r.items, model: OCR_MODELS[i], bytes: blob.size };
        } catch (e) {
          lastErr = e;
        }
      }
      const e = new Error((lastErr && lastErr.message) || '识别失败');
      e.code = 'ocr_failed';
      throw e;
    },

    analyzeMistakes: async function (items, onProgress) {
      const budget = Math.max(150000, items.length * 90000);
      const ctl = new AbortController();
      const timer = setTimeout(() => ctl.abort(), budget);
      let answer = '';
      try {
        const res = await fetch('/api/ai', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ messages: analyzeBody(items), temperature: 0.4 }),
          signal: ctl.signal
        });
        if (!res.ok) throw new Error(await failText(res, 'NAS 解析接口'));
        answer = await readSSE(res, onProgress, ctl.signal);
      } catch (e) {
        if (e.name === 'AbortError') {
          const t = new Error('AI 解析超时（' + Math.round(budget / 1000) + ' 秒）');
          t.code = 'timeout';
          throw t;
        }
        throw e;
      } finally {
        clearTimeout(timer);
      }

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

  window.Cuoti = { cloud: null, auth, db, llm, isNas: true };
})();
