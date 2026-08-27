'use client';

import { useEffect, useMemo, useState } from 'react';

type Section = 'today' | 'recent' | 'memories' | 'settings';
type CallState = 'idle' | 'ringing' | 'connected' | 'ended';

type Companion = {
  name: string;
  identity: string;
  relationship: string;
  voice: string;
};

type CallRecord = {
  id: number;
  date: string;
  time: string;
  duration: string;
  summary: string;
  status: '完成' | '中断';
};

const defaultCompanion: Companion = {
  name: '林槿',
  identity: '认识很多年的朋友，总能听懂话里的停顿',
  relationship: '认识很久的朋友',
  voice: '温柔、自然，语速偏慢',
};

const navItems: Array<{ id: Section; index: string; label: string }> = [
  { id: 'today', index: '01', label: '今天' },
  { id: 'recent', index: '02', label: '最近通话' },
  { id: 'memories', index: '03', label: '共同记忆' },
  { id: 'settings', index: '04', label: '设置' },
];

const initialCalls: CallRecord[] = [
  { id: 1, date: '8 月 26 日', time: '22:14', duration: '18:42', summary: '聊了客户提案、最近的睡眠，以及周末想去散步。', status: '完成' },
  { id: 2, date: '8 月 25 日', time: '19:36', duration: '07:18', summary: '下班路上短聊。林槿记住了你不喜欢被立刻给建议。', status: '完成' },
  { id: 3, date: '8 月 23 日', time: '23:01', duration: '12:05', summary: '说起大学同学和一首很久没听的歌。', status: '完成' },
];

const memories = [
  { label: '未来事件', title: '今天要见重要客户', detail: '这次提案准备了两周，既期待又有点紧张。', meta: '今天 · 等待追问', tone: 'sage' },
  { label: '生活状态', title: '最近睡眠不太好', detail: '连续三晚睡得晚。关心时不要说教，也不要立刻给方案。', meta: '3 天前更新', tone: 'paper' },
  { label: '相处偏好', title: '先听完，再回应', detail: '遇到工作烦恼时，你更喜欢有人先听懂情绪。', meta: '被提及 4 次', tone: 'paper' },
  { label: '共同经历', title: '雨天的大学操场', detail: '你们第一次聊到真正重要的事，是在一场突如其来的雨里。', meta: '长期记忆', tone: 'dark' },
];

function formatDuration(totalSeconds: number) {
  const minutes = Math.floor(totalSeconds / 60).toString().padStart(2, '0');
  const seconds = (totalSeconds % 60).toString().padStart(2, '0');
  return `${minutes}:${seconds}`;
}

export default function Home() {
  const [section, setSection] = useState<Section>('today');
  const [companion, setCompanion] = useState(defaultCompanion);
  const [calls, setCalls] = useState(initialCalls);
  const [callState, setCallState] = useState<CallState>('idle');
  const [callSeconds, setCallSeconds] = useState(0);
  const [muted, setMuted] = useState(false);
  const [interrupted, setInterrupted] = useState(false);
  const [editorOpen, setEditorOpen] = useState(false);
  const [persistLocally, setPersistLocally] = useState(true);

  useEffect(() => {
    const saved = window.localStorage.getItem('taya-web-companion');
    if (!saved) return;
    try {
      // The server renders the safe demo profile; browser-only preferences are
      // intentionally hydrated after mount to avoid reading localStorage in SSR.
      // eslint-disable-next-line react-hooks/set-state-in-effect
      setCompanion(JSON.parse(saved) as Companion);
    } catch {
      window.localStorage.removeItem('taya-web-companion');
    }
  }, []);

  useEffect(() => {
    if (callState !== 'connected') return;
    const timer = window.setInterval(() => setCallSeconds((value) => value + 1), 1000);
    return () => window.clearInterval(timer);
  }, [callState]);

  const firstName = companion.name.trim().slice(-1) || 'T';

  function startCall() {
    setCallSeconds(0);
    setMuted(false);
    setInterrupted(false);
    setCallState('ringing');
  }

  function endCall() {
    const duration = formatDuration(callSeconds);
    setCalls((current) => [
      {
        id: Date.now(),
        date: '今天',
        time: new Intl.DateTimeFormat('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false }).format(new Date()),
        duration,
        summary: '静音网页模拟：验证了接通、静音、打断和挂断状态。',
        status: '完成',
      },
      ...current,
    ]);
    setCallState('ended');
  }

  function saveCompanion(next: Companion) {
    setCompanion(next);
    if (persistLocally) {
      window.localStorage.setItem('taya-web-companion', JSON.stringify(next));
    } else {
      window.localStorage.removeItem('taya-web-companion');
    }
    setEditorOpen(false);
  }

  function changePersistence(enabled: boolean) {
    setPersistLocally(enabled);
    if (enabled) {
      window.localStorage.setItem('taya-web-companion', JSON.stringify(companion));
    } else {
      window.localStorage.removeItem('taya-web-companion');
    }
  }

  return (
    <main className="taya-shell">
      <aside className="sidebar">
        <div className="brand-row">
          <span className="brand-mark" aria-hidden="true">T</span>
          <div>
            <strong>Taya</strong>
            <span>网页验证台</span>
          </div>
        </div>

        <nav aria-label="主要导航" className="main-nav">
          {navItems.map((item) => (
            <button
              key={item.id}
              className={`nav-item${section === item.id ? ' active' : ''}`}
              onClick={() => setSection(item.id)}
            >
              <span>{item.index}</span>{item.label}
            </button>
          ))}
        </nav>

        <div className="sidebar-person">
          <div className="mini-avatar">{firstName}</div>
          <div><strong>{companion.name}</strong><span>{companion.relationship}</span></div>
          <button aria-label="编辑 TA" onClick={() => setEditorOpen(true)}>•••</button>
        </div>

        <div className="prototype-note">
          <span className="quiet-dot" />
          <p><strong>静音原型</strong>不会访问麦克风，也不会播放声音。</p>
        </div>
      </aside>

      <section className="workspace">
        <header className="topbar">
          <div>
            <p className="eyebrow">TAYA · LOCAL PROTOTYPE</p>
            <h1>{section === 'today' ? '下午好，今天想和她聊聊吗？' : navItems.find((item) => item.id === section)?.label}</h1>
          </div>
          <button className="ghost-button" onClick={() => setEditorOpen(true)}>编辑固定 TA</button>
        </header>

        {section === 'today' && (
          <TodayView companion={companion} firstName={firstName} onCall={startCall} />
        )}
        {section === 'recent' && <RecentView calls={calls} onCall={startCall} />}
        {section === 'memories' && <MemoriesView />}
        {section === 'settings' && (
          <SettingsView
            persistLocally={persistLocally}
            onPersistenceChange={changePersistence}
            onReset={() => saveCompanion(defaultCompanion)}
          />
        )}
      </section>

      <ContextPanel />

      {callState !== 'idle' && (
        <CallOverlay
          companion={companion}
          firstName={firstName}
          state={callState}
          seconds={callSeconds}
          muted={muted}
          interrupted={interrupted}
          onConnect={() => setCallState('connected')}
          onMute={() => setMuted((value) => !value)}
          onInterrupt={() => setInterrupted((value) => !value)}
          onEnd={endCall}
          onClose={() => setCallState('idle')}
        />
      )}

      {editorOpen && (
        <CompanionEditor
          companion={companion}
          onCancel={() => setEditorOpen(false)}
          onSave={saveCompanion}
        />
      )}
    </main>
  );
}

function TodayView({ companion, firstName, onCall }: { companion: Companion; firstName: string; onCall: () => void }) {
  return (
    <section className="call-stage">
      <div className="ambient-orb" aria-hidden="true" />
      <div className="avatar" aria-label={`${companion.name}的头像`}>{firstName}</div>
      <p className="presence"><span /> 随时都在</p>
      <h2>{companion.name}</h2>
      <p className="relationship">{companion.relationship} · 陪伴第 18 天</p>
      <p className="opening-line">“你昨天说今天要见客户。结束后，要不要跟我讲讲？”</p>
      <button className="call-button" onClick={onCall}>
        <span aria-hidden="true">↗</span>模拟通话
      </button>
      <p className="call-hint">仅验证界面和交互，不连接语音服务</p>
    </section>
  );
}

function RecentView({ calls, onCall }: { calls: CallRecord[]; onCall: () => void }) {
  return (
    <section className="content-view">
      <div className="content-intro">
        <p>每次结束后，只留下必要的摘要、时长和关系变化。</p>
        <button className="solid-small" onClick={onCall}>模拟新通话</button>
      </div>
      <div className="call-list">
        {calls.map((call) => (
          <article className="call-record" key={call.id}>
            <div className="record-date"><strong>{call.date}</strong><span>{call.time}</span></div>
            <div className="record-main"><p>{call.summary}</p><span>{call.status}</span></div>
            <time>{call.duration}</time>
          </article>
        ))}
      </div>
    </section>
  );
}

function MemoriesView() {
  const [filter, setFilter] = useState('全部');
  const filters = ['全部', '未来事件', '生活状态', '相处偏好'];
  const visible = filter === '全部' ? memories : memories.filter((memory) => memory.label === filter);

  return (
    <section className="content-view">
      <div className="content-intro memory-intro">
        <p>这里不是聊天记录，而是帮助固定 TA 延续关系的关键事实。</p>
        <div className="filter-row">
          {filters.map((item) => <button key={item} className={filter === item ? 'selected' : ''} onClick={() => setFilter(item)}>{item}</button>)}
        </div>
      </div>
      <div className="memory-grid">
        {visible.map((memory) => (
          <article className={`memory-tile ${memory.tone}`} key={memory.title}>
            <span>{memory.label}</span><h3>{memory.title}</h3><p>{memory.detail}</p><small>{memory.meta}</small>
          </article>
        ))}
      </div>
    </section>
  );
}

function SettingsView({
  persistLocally,
  onPersistenceChange,
  onReset,
}: {
  persistLocally: boolean;
  onPersistenceChange: (enabled: boolean) => void;
  onReset: () => void;
}) {
  return (
    <section className="content-view settings-view">
      <div className="settings-card">
        <p className="eyebrow">PROTOTYPE STATUS</p>
        <h2>当前是纯前端静音验证版</h2>
        <div className="status-grid">
          <div><span>语音服务</span><strong>未连接</strong></div>
          <div><span>麦克风</span><strong>不会请求</strong></div>
          <div><span>声音输出</span><strong>永久静音</strong></div>
          <div><span>Search</span><strong>关闭</strong></div>
        </div>
      </div>
      <div className="setting-row">
        <div><strong>在浏览器保存 TA 设置</strong><p>只使用这台电脑的浏览器存储，不上传云端。</p></div>
        <button role="switch" aria-checked={persistLocally} className={`switch${persistLocally ? ' on' : ''}`} onClick={() => onPersistenceChange(!persistLocally)}><span /></button>
      </div>
      <div className="setting-row danger-row">
        <div><strong>恢复演示数据</strong><p>把固定 TA 恢复为网页原型的默认示例。</p></div>
        <button className="outline-small" onClick={onReset}>恢复默认</button>
      </div>
    </section>
  );
}

function ContextPanel() {
  return (
    <aside className="context-panel">
      <div className="panel-heading">
        <div><p className="eyebrow">CONTEXT</p><h2>这次可以聊</h2></div>
        <span className="count-chip">3</span>
      </div>
      <article className="memory-card featured"><span className="card-label">今天</span><h3>客户见面</h3><p>你说这次提案准备了两周，既期待又有点紧张。</p></article>
      <article className="memory-card"><span className="card-label">最近记住</span><h3>睡眠不太好</h3><p>连续三晚睡得晚。她会自然关心，但不会说教。</p></article>
      <article className="memory-card"><span className="card-label">关系变化</span><h3>更愿意分享了</h3><p>近五次通话里，你主动讲起工作和家人的次数增加。</p></article>
      <p className="context-footnote">这些内容只用于原型展示，可在“共同记忆”中调整视觉结构。</p>
    </aside>
  );
}

function CallOverlay({
  companion, firstName, state, seconds, muted, interrupted, onConnect, onMute, onInterrupt, onEnd, onClose,
}: {
  companion: Companion; firstName: string; state: CallState; seconds: number; muted: boolean; interrupted: boolean;
  onConnect: () => void; onMute: () => void; onInterrupt: () => void; onEnd: () => void; onClose: () => void;
}) {
  return (
    <div className="modal-backdrop" role="dialog" aria-modal="true" aria-label="静音通话模拟">
      <section className="call-modal">
        <div className="silent-banner"><span /> 静音模拟 · 不会访问麦克风或播放声音</div>
        <div className="call-avatar">{firstName}</div>
        <p className="call-status">{state === 'ringing' ? '模拟响铃中 · 第 1 声' : state === 'connected' ? formatDuration(seconds) : '通话已结束'}</p>
        <h2>{companion.name}</h2>

        {state === 'ringing' && <button className="connect-button" onClick={onConnect}>模拟接通</button>}
        {state === 'connected' && (
          <>
            <div className="transcript-card">
              <span>{companion.name}</span>
              <p>{interrupted ? '已模拟用户打断：播放队列已清空，旧内容不会恢复。' : '见完客户了吗？不急，你可以慢慢讲。'}</p>
            </div>
            <div className="call-controls">
              <button className={muted ? 'active' : ''} onClick={onMute}><span>{muted ? '静' : '麦'}</span>{muted ? '已静音' : '静音'}</button>
              <button className={interrupted ? 'active' : ''} onClick={onInterrupt}><span>断</span>模拟打断</button>
              <button className="hangup" onClick={onEnd}><span>×</span>挂断</button>
            </div>
          </>
        )}
        {state === 'ended' && (
          <div className="ended-panel"><p>已生成一条本地模拟通话记录。</p><button className="connect-button" onClick={onClose}>返回 Taya</button></div>
        )}
        {state !== 'connected' && state !== 'ended' && <button className="text-button" onClick={onClose}>取消</button>}
      </section>
    </div>
  );
}

function CompanionEditor({ companion, onCancel, onSave }: { companion: Companion; onCancel: () => void; onSave: (value: Companion) => void }) {
  const [step, setStep] = useState(0);
  const [draft, setDraft] = useState(companion);
  const steps = ['TA 是谁？', 'TA 叫什么？', '你们是什么关系？', '选择相处的声音感'];
  const canContinue = useMemo(() => {
    if (step === 0) return draft.identity.trim().length > 0;
    if (step === 1) return draft.name.trim().length > 0;
    if (step === 2) return draft.relationship.trim().length > 0;
    return draft.voice.trim().length > 0;
  }, [draft, step]);

  return (
    <div className="modal-backdrop editor-backdrop" role="dialog" aria-modal="true" aria-label="编辑固定 TA">
      <section className="editor-modal">
        <header className="editor-header">
          <div><p className="eyebrow">固定 TA · {step + 1} / 4</p><h2>{steps[step]}</h2></div>
          <button aria-label="关闭" onClick={onCancel}>×</button>
        </header>
        <div className="progress-track"><span style={{ width: `${(step + 1) * 25}%` }} /></div>

        <div className="editor-body">
          {step === 0 && <ChoiceStep values={['认识很多年的朋友，总能听懂话里的停顿', '曾经很亲近、现在重新联系的人', '温柔但有边界的长期陪伴者']} selected={draft.identity} onSelect={(identity) => setDraft({ ...draft, identity })} customLabel="都不是，我自己描述" />}
          {step === 1 && <label className="large-input"><span>名字会出现在每一段共同记忆里</span><input autoFocus value={draft.name} maxLength={12} placeholder="输入 TA 的名字" onChange={(event) => setDraft({ ...draft, name: event.target.value })} /></label>}
          {step === 2 && <ChoiceStep values={['认识很久的朋友', '彼此信任的知己', '正在重新靠近的人']} selected={draft.relationship} onSelect={(relationship) => setDraft({ ...draft, relationship })} customLabel="都不准确，我自己描述" />}
          {step === 3 && <ChoiceStep values={['温柔、自然，语速偏慢', '清醒、利落，偶尔有点毒舌', '松弛、亲近，像深夜老朋友']} selected={draft.voice} onSelect={(voice) => setDraft({ ...draft, voice })} customLabel="自定义声音感觉" note="这里只记录偏好，不会播放任何试听声音。" />}
        </div>

        <footer className="editor-footer">
          <button className="outline-small" onClick={() => step === 0 ? onCancel() : setStep((value) => value - 1)}>{step === 0 ? '取消' : '上一步'}</button>
          <button className="solid-small" disabled={!canContinue} onClick={() => step === 3 ? onSave(draft) : setStep((value) => value + 1)}>{step === 3 ? '保存固定 TA' : '继续'}</button>
        </footer>
      </section>
    </div>
  );
}

function ChoiceStep({ values, selected, onSelect, customLabel, note }: { values: string[]; selected: string; onSelect: (value: string) => void; customLabel: string; note?: string }) {
  const isPreset = values.includes(selected);
  return (
    <div className="choice-list">
      {values.map((value, index) => <button key={value} className={selected === value ? 'selected' : ''} onClick={() => onSelect(value)}><span>0{index + 1}</span><strong>{value}</strong><i>{selected === value ? '✓' : '→'}</i></button>)}
      <label className={`custom-choice${!isPreset ? ' selected' : ''}`}><span>{customLabel}</span><input value={isPreset ? '' : selected} placeholder="写下你自己的描述" onChange={(event) => onSelect(event.target.value)} /></label>
      {note && <p className="choice-note">{note}</p>}
    </div>
  );
}
