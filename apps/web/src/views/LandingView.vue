<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue';
import { SEO_ARTICLES } from '../content/articles.ts';
import { useTheme } from '../state/useTheme.ts';
import { useAccount } from '../state/useAccount.ts';
import sproutIcon from '../assets/sprout.svg';
import coastDay from '../assets/coast-day.webp';
import coastNight from '../assets/coast-night.webp';
import focusDay from '../assets/scenes/focus-day.jpg';
import focusNight from '../assets/scenes/focus-night.jpg';
import projectsDay from '../assets/scenes/projects-day.jpg';
import projectsNight from '../assets/scenes/projects-night.jpg';
import habitsDay from '../assets/scenes/habits-day.jpg';
import habitsNight from '../assets/scenes/habits-night.jpg';
import reviewDay from '../assets/scenes/review-day.jpg';
import reviewNight from '../assets/scenes/review-night.jpg';

interface DownloadManifest {
  version: string;
  releasedAt?: string;
  setupUrl?: string;
  setupSize?: string;
  portableUrl?: string;
  portableSize?: string;
}

const { resolved, choose } = useTheme();
const account = useAccount();
const isDark = computed(() => resolved.value === 'dark');

const heroBg = computed(() => (isDark.value ? coastNight : coastDay));
const sceneFocus = computed(() => (isDark.value ? focusNight : focusDay));
const sceneProjects = computed(() => (isDark.value ? projectsNight : projectsDay));
const sceneHabits = computed(() => (isDark.value ? habitsNight : habitsDay));
const sceneReview = computed(() => (isDark.value ? reviewNight : reviewDay));

// Interactive hero demo tasks so visitors can feel EchoTodo's micro-feedback right on the landing page
const demoTasks = reactive([
  { id: 'd1', title: '整理本周产品迭代手帐', tag: '产品上线', color: '#3b73a5', important: true, done: true },
  { id: 'd2', title: '下午三点前确认桌面悬浮便签细节', tag: '产品上线', color: '#3b73a5', important: true, done: false },
  { id: 'd3', title: '傍晚散步二十分钟，买一束鲜花', tag: '生活', color: '#588a69', important: false, done: false },
]);
const demoHabitChecked = ref(false);
const demoDoneCount = computed(() => demoTasks.filter((t) => t.done).length);

const manifest = ref<DownloadManifest>({
  version: 'v0.3.0',
  setupUrl: '/downloads/EchoTodo-Setup-latest.exe',
  setupSize: '安装版 (.exe)',
  portableUrl: '/downloads/EchoTodo-Windows-x64-latest.zip',
  portableSize: '便携版 (.zip)',
});
const manifestLoaded = ref(false);
const downloadNotice = ref('');
const checkingDownload = ref<'setup' | 'portable' | null>(null);

onMounted(async () => {
  try {
    const res = await fetch('/downloads/latest.json', { cache: 'no-cache' });
    if (res.ok) {
      const contentType = res.headers.get('content-type') || '';
      if (contentType.includes('application/json')) {
        const data = (await res.json()) as Partial<DownloadManifest>;
        if (data.version) {
          manifest.value = {
            version: data.version,
            releasedAt: data.releasedAt,
            setupUrl: data.setupUrl || '/downloads/EchoTodo-Setup-latest.exe',
            setupSize: data.setupSize || '安装版 (.exe)',
            portableUrl: data.portableUrl || '/downloads/EchoTodo-Windows-x64-latest.zip',
            portableSize: data.portableSize || '便携版 (.zip)',
          };
          manifestLoaded.value = true;
        }
      }
    }
  } catch {
    // Silent fallback when latest.json is not yet published
  }
});

async function triggerDownload(kind: 'setup' | 'portable') {
  downloadNotice.value = '';
  const url = kind === 'setup' ? manifest.value.setupUrl : manifest.value.portableUrl;
  if (!url) return;

  checkingDownload.value = kind;
  try {
    const head = await fetch(url, { method: 'HEAD', cache: 'no-cache' });
    const ct = head.headers.get('content-type') || '';
    // Guard against SPA html fallback if nginx hasn't mounted /downloads yet
    if (head.ok && !ct.includes('text/html')) {
      const link = document.createElement('a');
      link.href = url;
      link.setAttribute('download', '');
      document.body.appendChild(link);
      link.click();
      document.body.removeChild(link);
      return;
    }
    downloadNotice.value =
      kind === 'setup'
        ? 'Windows 安装程序（Setup.exe）正在打包上传中，你也可以尝试绿色便携版，或直接打开免安装网页版体验全部功能。'
        : 'Windows 绿色便携包（.zip）正在打包上传中，你可以先直接点击「打开网页版」免安装使用。';
  } catch {
    downloadNotice.value = '暂时无法连接下载节点，你可以先直接打开网页版免安装使用。';
  } finally {
    checkingDownload.value = null;
  }
}

function toggleTheme() {
  choose(isDark.value ? 'light' : 'dark');
}

function scrollToSection(id: string) {
  document.getElementById(id)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
}
</script>

<template>
  <div class="landing-root">
    <!-- Top Glass Navigation -->
    <header class="landing-topbar">
      <div class="landing-topbar-inner">
        <RouterLink to="/" class="landing-brand" aria-label="回响 EchoTodo 首页">
          <img :src="sproutIcon" width="36" height="36" alt="" />
          <div class="landing-brand-text">
            <strong>回响</strong>
            <span>EchoTodo</span>
          </div>
        </RouterLink>

        <nav class="landing-nav-links" aria-label="官网导览">
          <button type="button" @click="scrollToSection('features')">功能亮点</button>
          <button type="button" @click="scrollToSection('desktop-mini')">桌面悬浮便签</button>
          <RouterLink to="/articles" class="landing-nav-anchor">手帐专栏</RouterLink>
          <button type="button" @click="scrollToSection('downloads')">客户端下载</button>
        </nav>

        <div class="landing-nav-actions">
          <button
            type="button"
            class="landing-theme-btn"
            :title="isDark ? '切换为晴日手帐（浅色）' : '切换为星夜海岸（深色）'"
            :aria-label="isDark ? '切换浅色模式' : '切换深色模式'"
            @click="toggleTheme"
          >
            {{ isDark ? '☀ 晴日' : '☾ 星夜' }}
          </button>
          <RouterLink to="/today" class="landing-enter-pill">
            {{ account.user ? `进入工作区 (@${account.user.nickname || account.user.username})` : '打开网页版 →' }}
          </RouterLink>
        </div>
      </div>
    </header>

    <!-- Section 1: Hero Showcase -->
    <section class="landing-hero">
      <div class="hero-backdrop" aria-hidden="true">
        <img :src="heroBg" alt="" />
        <div class="hero-backdrop-wash"></div>
      </div>

      <div class="landing-container hero-grid">
        <div class="hero-copy">
          <div class="hero-eyebrow">
            <span class="eyebrow-dot"></span>
            <span>手帐式待办 · 多端云同步 · 无惩罚温和陪伴</span>
          </div>

          <h1 class="hero-title">
            凡有所行，皆有回响
            <span>把琐碎日常，过成一页页踏实手帐。</span>
          </h1>

          <p class="hero-desc">
            记下事情，逐件完成。在海风与吉卜力式的手绘风景里从容排期、专注计时、组队打卡；不催促、不扣分、不监控屏幕，让每一件小事的落地都留下温暖的回响。
          </p>

          <div class="hero-cta-group">
            <button
              type="button"
              class="cta-btn cta-primary"
              :disabled="checkingDownload !== null"
              @click="triggerDownload('setup')"
            >
              <svg viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
                <path d="M2.5 4.3 9 3.4v6.1H2.5V4.3Zm7.5-1 8-1.1v7.3h-8V3.3ZM2.5 10.5H9v6.1l-6.5-.9v-5.2Zm7.5 0h8v7.3l-8-1.1v-6.2Z" />
              </svg>
              <div class="cta-btn-copy">
                <strong>{{ checkingDownload === 'setup' ? '正在准备下载…' : '下载 Windows 客户端' }}</strong>
                <small>{{ manifest.version }} · 安装版 Setup.exe（含桌面悬浮便签）</small>
              </div>
            </button>

            <RouterLink to="/today" class="cta-btn cta-secondary">
              <div class="cta-btn-copy">
                <strong>✨ 直接打开网页版</strong>
                <small>免安装即开即用 · 支持本机离线与云端同步</small>
              </div>
            </RouterLink>
          </div>

          <div class="hero-sub-links">
            <button
              type="button"
              class="sub-link-btn"
              :disabled="checkingDownload !== null"
              @click="triggerDownload('portable')"
            >
              📦 下载 Windows 绿色免安装便携版 (.zip)
            </button>
            <span class="sub-divider">·</span>
            <button type="button" class="sub-link-btn" @click="scrollToSection('downloads')">
              查看 macOS / iOS 多端状态 ↓
            </button>
          </div>

          <div v-if="downloadNotice" class="landing-download-notice" role="status">
            <span>{{ downloadNotice }}</span>
            <RouterLink to="/today" class="notice-go-web">立即体验网页版 →</RouterLink>
          </div>
        </div>

        <!-- Interactive Live Journal + Floating Sticky Note Mockup -->
        <div class="hero-stage" aria-label="产品界面交互预览">
          <div class="mock-main-window">
            <div class="mock-coast-banner" :style="{ backgroundImage: `url(${heroBg})` }">
              <div class="mock-coast-overlay">
                <div class="mock-coast-top">
                  <div>
                    <strong>今天</strong>
                    <span>12月29日 · 农历十一月十八</span>
                  </div>
                  <span class="mock-echo-chip">✦ 昨日回响：先完成最重要的一件小事</span>
                </div>
              </div>
            </div>

            <div class="mock-body">
              <div class="mock-habit-bar">
                <span class="mock-section-tag">今日打卡</span>
                <button
                  type="button"
                  class="mock-habit-pill"
                  :class="{ checked: demoHabitChecked }"
                  @click="demoHabitChecked = !demoHabitChecked"
                >
                  <span>{{ demoHabitChecked ? '✓' : '○' }}</span>
                  晨间阅读 20 分钟
                  <small>{{ demoHabitChecked ? '已点亮' : '点我试试' }}</small>
                </button>
              </div>

              <div class="mock-list-head">
                <span>今日清单（可点击勾选体验）</span>
                <small>{{ demoDoneCount }} / {{ demoTasks.length }} 已完成</small>
              </div>

              <ul class="mock-task-list">
                <li
                  v-for="item in demoTasks"
                  :key="item.id"
                  :class="{ 'is-done': item.done }"
                  @click="item.done = !item.done"
                >
                  <span class="mock-check" :class="{ checked: item.done }">
                    <template v-if="item.done">✓</template>
                  </span>
                  <div class="mock-task-main">
                    <span class="mock-task-title">{{ item.title }}</span>
                    <div class="mock-task-badges">
                      <span class="mock-proj-pill" :style="{ '--p-color': item.color }">
                        <i></i>{{ item.tag }}
                      </span>
                      <span v-if="item.important && !item.done" class="mock-star-pill">★ 重要</span>
                    </div>
                  </div>
                </li>
              </ul>
            </div>
          </div>

          <!-- Overlapping Top-Right Desktop Floating Sticky Note Preview -->
          <div class="mock-floating-note" aria-hidden="true">
            <div class="mock-note-accent"></div>
            <div class="mock-note-head">
              <img :src="sproutIcon" width="18" height="18" alt="" />
              <strong>今天</strong>
              <span class="mock-note-count">{{ demoDoneCount }}/{{ demoTasks.length }}</span>
              <span class="mock-note-pins">📌 88%</span>
            </div>
            <div class="mock-note-focus">⏱ 21:45 · 专注推进中 ⏸</div>
            <div class="mock-note-input">＋ 记一件事，回车加入今天</div>
            <div class="mock-note-caption">Windows 桌面端独享 · 右上角置顶悬浮便签</div>
          </div>
        </div>
      </div>
    </section>

    <!-- Section 2: Desktop Exclusive Highlight + 4 Core Feature Stories -->
    <section id="features" class="landing-section">
      <div class="landing-container">
        <div class="section-intro">
          <span class="section-kicker">CORE EXPERIENCE</span>
          <h2>不止是清单，更是一本懂分寸的日常手帐</h2>
          <p>围绕「记录 → 安排 → 专注 → 完成 → 回顾」打磨每一个高频细节，既顺手好用，又赏心悦目。</p>
        </div>

        <div class="feature-bento">
          <!-- Feature 1 -->
          <article class="bento-card">
            <div class="bento-art">
              <img :src="sceneReview" alt="随手快记与多维日程插画" loading="lazy" />
            </div>
            <div class="bento-content">
              <span class="bento-tag">01 · 记录与排期</span>
              <h3>自然口令快记，清单、四象限与农历月历自由切换</h3>
              <p>
                输入 <code>明天 准备周会材料 !</code> 自动识别排期与重要星标；支持跨天总任务与子步骤、四象限拖拽归类、带农历节日的迷你月历。前几天没顾上的逾期事项，一键即可温和顺延到今天。
              </p>
            </div>
          </article>

          <!-- Feature 2: Desktop Floating Note -->
          <article id="desktop-mini" class="bento-card is-highlighted">
            <div class="bento-art">
              <img :src="heroBg" alt="Windows 桌面端右上角悬浮便签" loading="lazy" />
              <span class="desktop-exclusive-badge">Windows 客户端专属</span>
            </div>
            <div class="bento-content">
              <span class="bento-tag">02 · 桌面效率利器</span>
              <h3>右上角置顶悬浮便签 + 全局快捷键快记</h3>
              <p>
                写代码、看文档或开会时，一键把主窗口收进屏幕右上角化作半透明手帐便签：支持三档透明度切换、四边自由拉伸大小、<code>Alt + Shift + E</code> 全局随时唤出快记、关闭自动常驻系统托盘。
              </p>
            </div>
          </article>

          <!-- Feature 3: Projects & Teams -->
          <article class="bento-card">
            <div class="bento-art">
              <img :src="sceneProjects" alt="轻手帐项目管理与小队协作" loading="lazy" />
            </div>
            <div class="bento-content">
              <span class="bento-tag">03 · 项目管事 · 打卡管习惯 · 小队管人</span>
              <h3>个人轻项目管理，也能一键邀好友共创共练</h3>
              <p>
                内置产品上线、学习冲刺等手帐模板，同一批任务支持清单、三列看板、阶段路线图查看；既有公开打卡大厅同行点亮，也能用 6 位邀请码组建好友小队，共享协作项目或设定完工心愿奖励。
              </p>
            </div>
          </article>

          <!-- Feature 4: Pomodoro & Yesterday's Echo -->
          <article class="bento-card">
            <div class="bento-art">
              <img :src="sceneFocus" alt="手绘番茄钟与昨日回响" loading="lazy" />
            </div>
            <div class="bento-content">
              <span class="bento-tag">04 · 专注与回响闭环</span>
              <h3>手绘番茄钟陪伴，睡前一句话化作次日「昨日回响」</h3>
              <p>
                倒计时、正计时与温和娱乐预算并行，侧栏实时显示剩余时间；夜晚在横格信笺写下留给明天的一句话，次日清晨自动浮现在今天页顶图，达成目标还能导出精美手帐纪念卡 PNG。
              </p>
            </div>
          </article>
        </div>
      </div>
    </section>

    <!-- Section 3: Three Gentle Promises -->
    <section id="philosophy" class="landing-section philosophy-section">
      <div class="landing-container">
        <div class="section-intro">
          <span class="section-kicker">OUR PROMISE</span>
          <h2>克制而诚实的「三不原则」</h2>
          <p>好的工具应该帮你卸下焦虑，而不是成为新的压力来源。</p>
        </div>

        <div class="promise-grid">
          <div class="promise-card">
            <span class="promise-num">🌱 不惩罚中断</span>
            <h3>延期不扣分，离开不衰败</h3>
            <p>生活总有忙乱的时候。断签不会清零惩罚，任务改期也不会出现刺眼的红色警告，只安静记录你每一次真实的推进与点亮。</p>
          </div>

          <div class="promise-card">
            <span class="promise-num">🔒 不监控隐私</span>
            <h3>不读屏幕，数据去留自由</h3>
            <p>娱乐预算仅做温和提醒，绝不监控进程或强制锁屏。未登录可纯本机离线使用并随时导入/导出 JSON 备份；登录后支持多端云同步。</p>
          </div>

          <div class="promise-card">
            <span class="promise-num">🍃 不堆砌后台感</span>
            <h3>保留纸笔手帐的呼吸感</h3>
            <p>拒绝冗杂的绩效报表与审批流，把项目、习惯、番茄钟与复盘收进温暖的纸张肌理与日夜手绘风景中。</p>
          </div>
        </div>
      </div>
    </section>

    <!-- Section 3.5: SEO Journal Articles Preview -->
    <section id="articles-preview" class="landing-section">
      <div class="landing-container">
        <div class="articles-preview-head">
          <div>
            <span class="section-kicker">ECHO JOURNAL</span>
            <h2>回响手帐专栏 · 效率与生活指南</h2>
          </div>
          <RouterLink to="/articles" class="view-all-articles">阅读全部 {{ SEO_ARTICLES.length }} 篇专栏文章 →</RouterLink>
        </div>

        <div class="landing-articles-grid">
          <RouterLink
            v-for="art in SEO_ARTICLES.slice(0, 4)"
            :key="art.slug"
            :to="`/articles/${art.slug}`"
            class="landing-article-card"
          >
            <div class="la-meta">
              <span class="la-cat">{{ art.category }}</span>
              <span>{{ art.readingMinutes }} 分钟阅读</span>
            </div>
            <h3>{{ art.title }}</h3>
            <p>{{ art.summary }}</p>
            <span class="la-read">阅读文章 →</span>
          </RouterLink>
        </div>
      </div>
    </section>

    <!-- Section 4: Multi-Platform Download Hub -->
    <section id="downloads" class="landing-section downloads-section">
      <div class="downloads-bg-art" aria-hidden="true">
        <img :src="sceneHabits" alt="" loading="lazy" />
        <div class="downloads-bg-fade"></div>
      </div>

      <div class="landing-container downloads-inner">
        <div class="section-intro">
          <span class="section-kicker">GET ECHOTODO</span>
          <h2>选择趁手的方式，开启你的回响手帐</h2>
          <p>同一云端账号下，桌面客户端与网页版项目、任务、习惯与小队进度自动同步。</p>
        </div>

        <div class="platform-grid">
          <!-- Windows Featured Card -->
          <article class="platform-card is-featured">
            <div class="platform-head">
              <div class="platform-icon win">
                <svg viewBox="0 0 20 20" fill="currentColor" aria-hidden="true">
                  <path d="M2.5 4.3 9 3.4v6.1H2.5V4.3Zm7.5-1 8-1.1v7.3h-8V3.3ZM2.5 10.5H9v6.1l-6.5-.9v-5.2Zm7.5 0h8v7.3l-8-1.1v-6.2Z" />
                </svg>
              </div>
              <div>
                <div class="platform-title-row">
                  <h3>Windows 桌面版</h3>
                  <span class="recommend-pill">主力推荐 · {{ manifest.version }}</span>
                </div>
                <small>支持 Windows 10 / 11 (64 位)</small>
              </div>
            </div>

            <ul class="platform-perks">
              <li>✓ 独享<strong>右上角置顶悬浮便签</strong>（三档透明度 · 八向自由拉伸）</li>
              <li>✓ 全局快捷键 <code>Alt + Shift + E</code> 跨软件随时秒记</li>
              <li>✓ 系统托盘安静常驻，本机高速存储 + 云端实时同步</li>
            </ul>

            <div class="win-download-buttons">
              <button
                type="button"
                class="dl-btn dl-primary"
                :disabled="checkingDownload !== null"
                @click="triggerDownload('setup')"
              >
                <strong>⬇ 下载安装程序 (Setup.exe)</strong>
                <small>自动创建桌面快捷方式与卸载入口 · {{ manifestLoaded ? manifest.setupSize : '推荐日常使用' }}</small>
              </button>

              <button
                type="button"
                class="dl-btn dl-outline"
                :disabled="checkingDownload !== null"
                @click="triggerDownload('portable')"
              >
                <strong>📦 下载绿色便携版 (.zip)</strong>
                <small>免安装解压即用 · {{ manifestLoaded ? manifest.portableSize : '适合便携目录' }}</small>
              </button>
            </div>
          </article>

          <!-- Web App Card -->
          <article class="platform-card">
            <div class="platform-head">
              <div class="platform-icon web">🌐</div>
              <div>
                <div class="platform-title-row">
                  <h3>Web 网页版</h3>
                  <span class="ready-pill">即开即用</span>
                </div>
                <small>电脑与手机现代浏览器均可访问</small>
              </div>
            </div>

            <ul class="platform-perks">
              <li>✓ 无需下载安装，打开浏览器即可使用完整清单与番茄钟</li>
              <li>✓ 响应式布局，手机浏览器也能随时打勾与打卡</li>
              <li>✓ 未登录保存在当前浏览器，登录后与桌面端无缝同步</li>
            </ul>

            <div class="platform-bottom">
              <RouterLink to="/today" class="dl-btn dl-web">
                <strong>✨ 立即进入网页版 →</strong>
                <small>echotodo.pdurl.cn/today</small>
              </RouterLink>
            </div>
          </article>

          <!-- macOS Card -->
          <article class="platform-card is-upcoming">
            <div class="platform-head">
              <div class="platform-icon apple">⌘</div>
              <div>
                <div class="platform-title-row">
                  <h3>macOS 桌面版</h3>
                  <span class="soon-pill">敬请期待</span>
                </div>
                <small>Apple Silicon & Intel</small>
              </div>
            </div>
            <p class="upcoming-desc">
              基于同源跨平台桌面架构适配中，将带来原生菜单栏常驻、快捷键快记与置顶悬浮便签体验。现阶段可直接使用 Web 网页版。
            </p>
          </article>

          <!-- iOS Card -->
          <article class="platform-card is-upcoming">
            <div class="platform-head">
              <div class="platform-icon ios">📱</div>
              <div>
                <div class="platform-title-row">
                  <h3>iOS 移动版</h3>
                  <span class="soon-pill">敬请期待</span>
                </div>
                <small>iPhone & iPad · 原生 SwiftUI</small>
              </div>
            </div>
            <p class="upcoming-desc">
              原生 SwiftUI 手帐客户端正在打磨签名与上架流程，掌上随时查看今日安排、一键习惯打卡与回响纪念册。
            </p>
          </article>
        </div>

        <div v-if="downloadNotice" class="landing-download-notice centered-notice" role="status">
          <span>{{ downloadNotice }}</span>
          <RouterLink to="/today" class="notice-go-web">立即体验网页版 →</RouterLink>
        </div>
      </div>
    </section>

    <!-- Footer -->
    <footer class="landing-footer">
      <div class="landing-container footer-inner">
        <div class="footer-brand">
          <img :src="sproutIcon" width="28" height="28" alt="" />
          <strong>回响 EchoTodo</strong>
          <span>· 念念不忘，必有回响</span>
        </div>
        <div class="footer-links">
          <RouterLink to="/today">进入网页工作区</RouterLink>
          <RouterLink to="/articles">手帐专栏文章</RouterLink>
          <button type="button" @click="scrollToSection('features')">功能介绍</button>
          <button type="button" @click="scrollToSection('downloads')">客户端下载</button>
          <button type="button" @click="toggleTheme">{{ isDark ? '浅色外观' : '深色外观' }}</button>
        </div>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.landing-root {
  min-height: 100dvh;
  background: var(--page);
  color: var(--ink);
  background-image: radial-gradient(circle, var(--dot) 0.85px, transparent 1px);
  background-size: 20px 20px;
}

.landing-container {
  width: min(1160px, calc(100% - 40px));
  margin-inline: auto;
}

/* Top Glass Navbar */
.landing-topbar {
  position: sticky;
  top: 0;
  z-index: 50;
  backdrop-filter: blur(14px);
  background: color-mix(in srgb, var(--page) 82%, transparent);
  border-bottom: 1px solid color-mix(in srgb, var(--line) 75%, transparent);
}

.landing-topbar-inner {
  width: min(1160px, calc(100% - 40px));
  height: 64px;
  margin-inline: auto;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
}

.landing-brand {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  text-decoration: none;
  color: var(--ink);
}

.landing-brand-text {
  display: flex;
  align-items: baseline;
  gap: 7px;
}

.landing-brand-text strong {
  font: 700 23px/1 var(--font-journal);
  letter-spacing: 0.04em;
}

.landing-brand-text span {
  font-size: 12px;
  color: var(--muted);
  font-weight: 500;
}

.landing-nav-links {
  display: flex;
  align-items: center;
  gap: 6px;
}

.landing-nav-links button,
.landing-nav-links .landing-nav-anchor {
  border: none;
  background: transparent;
  color: var(--muted);
  padding: 6px 12px;
  border-radius: 999px;
  font-size: 13.5px;
  font-weight: 500;
  text-decoration: none;
  cursor: pointer;
  transition: background 0.15s, color 0.15s;
}

.landing-nav-links button:hover,
.landing-nav-links .landing-nav-anchor:hover {
  background: var(--hover);
  color: var(--ink);
}

.landing-nav-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}

.landing-theme-btn {
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  padding: 6px 12px;
  border-radius: 999px;
  font-size: 12.5px;
  cursor: pointer;
  transition: border-color 0.15s, color 0.15s;
}

.landing-theme-btn:hover {
  border-color: var(--accent);
  color: var(--accent);
}

.landing-enter-pill {
  display: inline-flex;
  align-items: center;
  padding: 7px 16px;
  border-radius: 999px;
  background: var(--accent);
  color: var(--on-accent);
  font-size: 13px;
  font-weight: 600;
  text-decoration: none;
  transition: opacity 0.15s, transform 0.15s;
}

.landing-enter-pill:hover {
  opacity: 0.92;
  transform: translateY(-1px);
}

/* Hero Section */
.landing-hero {
  position: relative;
  overflow: hidden;
  padding: 54px 0 68px;
}

.hero-backdrop {
  position: absolute;
  inset: 0;
  z-index: 0;
  pointer-events: none;
}

.hero-backdrop img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 35%;
  opacity: 0.24;
  filter: saturate(1.08);
}

.hero-backdrop-wash {
  position: absolute;
  inset: 0;
  background: linear-gradient(
    180deg,
    color-mix(in srgb, var(--page) 55%, transparent) 0%,
    color-mix(in srgb, var(--page) 82%, transparent) 62%,
    var(--page) 100%
  );
}

.hero-grid {
  position: relative;
  z-index: 1;
  display: grid;
  grid-template-columns: minmax(0, 1.06fr) minmax(0, 0.94fr);
  gap: 44px;
  align-items: center;
}

.hero-eyebrow {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 5px 13px;
  border-radius: 999px;
  background: color-mix(in srgb, var(--surface) 88%, transparent);
  border: 1px solid var(--line);
  font-size: 12.5px;
  font-weight: 600;
  color: var(--accent);
  box-shadow: var(--shadow);
}

.eyebrow-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #588a69;
}

.hero-title {
  margin: 18px 0 16px;
  font: 700 clamp(34px, 4.2vw, 50px) / 1.22 var(--font-journal);
  letter-spacing: 0.02em;
  color: var(--ink);
}

.hero-title span {
  display: block;
  margin-top: 8px;
  font-size: clamp(22px, 2.5vw, 30px);
  font-weight: 600;
  color: color-mix(in srgb, var(--ink) 82%, var(--muted));
}

.hero-desc {
  margin: 0 0 26px;
  font-size: 15.5px;
  line-height: 1.78;
  color: var(--muted);
  max-width: 540px;
}

.hero-cta-group {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
}

.cta-btn {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  padding: 12px 20px;
  border-radius: 14px;
  text-decoration: none;
  text-align: left;
  cursor: pointer;
  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
}

.cta-btn:hover:not(:disabled) {
  transform: translateY(-2px);
}

.cta-primary {
  border: 1px solid var(--accent);
  background: var(--accent);
  color: var(--on-accent);
  box-shadow: 0 10px 24px color-mix(in srgb, var(--accent) 26%, transparent);
}

.cta-primary svg {
  width: 22px;
  height: 22px;
  flex: none;
}

.cta-secondary {
  border: 1.5px solid var(--line);
  background: color-mix(in srgb, var(--surface) 92%, transparent);
  color: var(--ink);
  box-shadow: var(--shadow);
}

.cta-secondary:hover {
  border-color: var(--accent);
}

.cta-btn-copy {
  display: grid;
  gap: 2px;
}

.cta-btn-copy strong {
  font-size: 15px;
  font-weight: 700;
  line-height: 1.25;
}

.cta-btn-copy small {
  font-size: 11.5px;
  opacity: 0.86;
  line-height: 1.3;
}

.hero-sub-links {
  margin-top: 14px;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  font-size: 12.5px;
  color: var(--muted);
}

.sub-link-btn {
  border: none;
  background: none;
  padding: 2px 0;
  color: var(--muted);
  font-size: 12.5px;
  cursor: pointer;
  text-decoration: underline;
  text-underline-offset: 4px;
  text-decoration-color: color-mix(in srgb, var(--muted) 45%, transparent);
}

.sub-link-btn:hover {
  color: var(--accent);
  text-decoration-color: var(--accent);
}

.landing-download-notice {
  margin-top: 14px;
  padding: 11px 14px;
  border-radius: 12px;
  border: 1px solid color-mix(in srgb, var(--warm, #b87d1c) 38%, var(--line));
  background: color-mix(in srgb, var(--butter, #ffe59e) 26%, var(--surface));
  font-size: 13px;
  line-height: 1.55;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}

.centered-notice {
  max-width: 720px;
  margin: 18px auto 0;
}

.notice-go-web {
  color: var(--accent);
  font-weight: 700;
  text-decoration: none;
  white-space: nowrap;
}

/* Interactive Hero Stage */
.hero-stage {
  position: relative;
  padding: 14px 18px 20px 0;
}

.mock-main-window {
  border-radius: 18px;
  overflow: hidden;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: 0 20px 48px rgba(18, 28, 45, 0.14);
}

.mock-coast-banner {
  height: 118px;
  background-size: cover;
  background-position: center 48%;
  position: relative;
}

.mock-coast-overlay {
  position: absolute;
  inset: 0;
  padding: 16px 18px;
  background: linear-gradient(180deg, rgba(16, 30, 48, 0.48), rgba(16, 30, 48, 0.24));
  color: #fff;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
}

.mock-coast-top {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 8px;
}

.mock-coast-top strong {
  display: block;
  font: 700 24px/1.15 var(--font-journal);
}

.mock-coast-top span {
  font-size: 11.5px;
  opacity: 0.92;
}

.mock-echo-chip {
  padding: 3px 10px;
  border-radius: 999px;
  background: rgba(15, 30, 48, 0.52);
  border: 1px solid rgba(255, 255, 255, 0.3);
  backdrop-filter: blur(6px);
  font-size: 11px !important;
}

.mock-body {
  padding: 14px 16px 16px;
  display: grid;
  gap: 12px;
}

.mock-habit-bar {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
}

.mock-section-tag {
  font-size: 11.5px;
  font-weight: 600;
  color: var(--muted);
}

.mock-habit-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font-size: 12px;
  cursor: pointer;
  transition: all 0.16s ease;
}

.mock-habit-pill.checked {
  background: color-mix(in srgb, #588a69 16%, var(--surface));
  border-color: color-mix(in srgb, #588a69 48%, var(--line));
  color: #467556;
  font-weight: 600;
}

.mock-habit-pill small {
  font-size: 10.5px;
  color: var(--muted);
}

.mock-list-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 12px;
  color: var(--muted);
}

.mock-task-list {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 7px;
}

.mock-task-list li {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  padding: 9px 11px;
  border-radius: 11px;
  border: 1px solid var(--line);
  background: var(--page);
  cursor: pointer;
  transition: background 0.15s, border-color 0.15s;
}

.mock-task-list li:hover {
  border-color: color-mix(in srgb, var(--accent) 42%, var(--line));
}

.mock-task-list li.is-done {
  opacity: 0.68;
  background: transparent;
}

.mock-check {
  width: 18px;
  height: 18px;
  margin-top: 1px;
  border-radius: 50%;
  border: 1.6px solid var(--muted);
  display: inline-grid;
  place-items: center;
  font-size: 11px;
  font-weight: 700;
  flex: none;
  transition: transform 0.16s cubic-bezier(0.34, 1.56, 0.64, 1), background 0.15s;
}

.mock-check.checked {
  background: var(--accent);
  border-color: var(--accent);
  color: var(--on-accent);
  transform: scale(1.08);
}

.mock-task-main {
  min-width: 0;
  display: grid;
  gap: 4px;
}

.mock-task-title {
  font-size: 13.5px;
  font-weight: 500;
  line-height: 1.35;
}

.mock-task-list li.is-done .mock-task-title {
  text-decoration: line-through;
  color: var(--muted);
}

.mock-task-badges {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}

.mock-proj-pill {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 1px 7px;
  border-radius: 999px;
  font-size: 10.5px;
  font-weight: 600;
  color: var(--p-color);
  background: color-mix(in srgb, var(--p-color) 13%, transparent);
}

.mock-proj-pill i {
  width: 5px;
  height: 5px;
  border-radius: 50%;
  background: var(--p-color);
}

.mock-star-pill {
  padding: 1px 7px;
  border-radius: 999px;
  font-size: 10.5px;
  font-weight: 600;
  background: color-mix(in srgb, var(--butter, #ffe59e) 55%, var(--surface));
  color: var(--warm, #9b6512);
}

/* Floating Sticky Note Overlay Card */
.mock-floating-note {
  position: absolute;
  right: -4px;
  bottom: -6px;
  width: 232px;
  border-radius: 14px;
  overflow: hidden;
  background: color-mix(in srgb, var(--surface) 94%, transparent);
  backdrop-filter: blur(12px);
  border: 1px solid color-mix(in srgb, var(--accent) 32%, var(--line));
  box-shadow: 0 16px 36px rgba(15, 24, 38, 0.22);
}

.mock-note-accent {
  height: 3px;
  background: linear-gradient(90deg, #4f8cc9, #e9b44c, #6ea986);
}

.mock-note-head {
  padding: 8px 10px;
  display: flex;
  align-items: center;
  gap: 6px;
  border-bottom: 1px solid var(--line);
  font-size: 12.5px;
}

.mock-note-count {
  padding: 1px 6px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-size: 10.5px;
  font-weight: 700;
}

.mock-note-pins {
  margin-left: auto;
  font-size: 10.5px;
  color: var(--muted);
}

.mock-note-focus {
  padding: 6px 10px;
  background: color-mix(in srgb, var(--accent) 12%, transparent);
  color: var(--accent);
  font-size: 11px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
}

.mock-note-input {
  margin: 8px 10px 6px;
  padding: 5px 9px;
  border-radius: 8px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--muted);
  font-size: 11px;
}

.mock-note-caption {
  padding: 0 10px 9px;
  font-size: 10.5px;
  color: var(--accent);
  font-weight: 600;
}

/* Sections */
.landing-section {
  padding: 68px 0;
}

.section-intro {
  text-align: center;
  max-width: 650px;
  margin: 0 auto 42px;
}

.section-kicker {
  display: inline-block;
  font-size: 11.5px;
  font-weight: 700;
  letter-spacing: 0.16em;
  color: var(--accent);
  margin-bottom: 8px;
}

.section-intro h2 {
  margin: 0 0 12px;
  font: 700 clamp(26px, 3vw, 34px) / 1.3 var(--font-journal);
}

.section-intro p {
  margin: 0;
  font-size: 14.5px;
  line-height: 1.7;
  color: var(--muted);
}

/* Feature Bento Grid */
.feature-bento {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 22px;
}

.bento-card {
  border-radius: 18px;
  overflow: hidden;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  display: flex;
  flex-direction: column;
  transition: transform 0.18s ease, border-color 0.18s ease;
}

.bento-card:hover {
  transform: translateY(-3px);
  border-color: color-mix(in srgb, var(--accent) 42%, var(--line));
}

.bento-card.is-highlighted {
  border-color: color-mix(in srgb, var(--accent) 48%, var(--line));
}

.bento-art {
  position: relative;
  height: 185px;
  overflow: hidden;
}

.bento-art img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 42%;
  transition: transform 0.4s ease;
}

.bento-card:hover .bento-art img {
  transform: scale(1.03);
}

.desktop-exclusive-badge {
  position: absolute;
  top: 12px;
  right: 12px;
  padding: 4px 11px;
  border-radius: 999px;
  background: rgba(18, 32, 52, 0.72);
  border: 1px solid rgba(255, 255, 255, 0.35);
  color: #ffe39f;
  font-size: 11.5px;
  font-weight: 700;
  backdrop-filter: blur(6px);
}

.bento-content {
  padding: 20px 22px 22px;
  display: grid;
  gap: 8px;
}

.bento-tag {
  font-size: 12px;
  font-weight: 700;
  color: var(--accent);
}

.bento-content h3 {
  margin: 0;
  font-size: 18px;
  font-weight: 700;
  line-height: 1.4;
}

.bento-content p {
  margin: 0;
  font-size: 13.8px;
  line-height: 1.72;
  color: var(--muted);
}

.bento-content code,
.platform-perks code {
  padding: 1px 6px;
  border-radius: 6px;
  background: var(--page);
  border: 1px solid var(--line);
  font-size: 12.5px;
  color: var(--ink);
}

/* Philosophy Section */
.philosophy-section {
  background: color-mix(in srgb, var(--sidebar) 65%, var(--page));
  border-block: 1px solid var(--line);
}

.promise-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 18px;
}

.promise-card {
  padding: 22px 22px 24px;
  border-radius: 16px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  display: grid;
  gap: 8px;
}

.promise-num {
  font-size: 13px;
  font-weight: 700;
  color: var(--accent);
}

.promise-card h3 {
  margin: 0;
  font: 700 19px/1.35 var(--font-journal);
}

.promise-card p {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.72;
  color: var(--muted);
}

/* Articles Preview Section on Homepage */
.articles-preview-head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 26px;
}

.articles-preview-head h2 {
  margin: 0;
  font: 700 clamp(24px, 2.8vw, 31px) / 1.3 var(--font-journal);
}

.view-all-articles {
  color: var(--accent);
  font-size: 13.5px;
  font-weight: 700;
  text-decoration: none;
}

.landing-articles-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}

.landing-article-card {
  padding: 20px 22px;
  border-radius: 16px;
  background: var(--surface);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  text-decoration: none;
  color: inherit;
  display: flex;
  flex-direction: column;
  gap: 8px;
  transition: transform 0.16s ease, border-color 0.16s ease;
}

.landing-article-card:hover {
  transform: translateY(-2px);
  border-color: color-mix(in srgb, var(--accent) 45%, var(--line));
}

.la-meta {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 12px;
  color: var(--muted);
}

.la-cat {
  padding: 2px 9px;
  border-radius: 999px;
  background: var(--accent-soft);
  color: var(--accent);
  font-weight: 700;
}

.landing-article-card h3 {
  margin: 0;
  font-size: 16.5px;
  font-weight: 700;
  line-height: 1.45;
}

.landing-article-card p {
  margin: 0;
  font-size: 13.2px;
  line-height: 1.65;
  color: var(--muted);
}

.la-read {
  margin-top: auto;
  padding-top: 4px;
  font-size: 12.8px;
  font-weight: 700;
  color: var(--accent);
}

/* Downloads Hub */
.downloads-section {
  position: relative;
  overflow: hidden;
}

.downloads-bg-art {
  position: absolute;
  inset: auto 0 0 0;
  height: 260px;
  z-index: 0;
  pointer-events: none;
}

.downloads-bg-art img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center 52%;
  opacity: 0.34;
}

.downloads-bg-fade {
  position: absolute;
  inset: 0;
  background: linear-gradient(180deg, var(--page) 0%, transparent 100%);
}

.downloads-inner {
  position: relative;
  z-index: 1;
}

.platform-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}

.platform-card {
  padding: 22px 24px;
  border-radius: 18px;
  background: color-mix(in srgb, var(--surface) 94%, transparent);
  backdrop-filter: blur(8px);
  border: 1px solid var(--line);
  box-shadow: var(--shadow);
  display: flex;
  flex-direction: column;
  gap: 14px;
}

.platform-card.is-featured {
  border-width: 1.5px;
  border-color: color-mix(in srgb, var(--accent) 55%, var(--line));
}

.platform-head {
  display: flex;
  align-items: center;
  gap: 14px;
}

.platform-icon {
  width: 44px;
  height: 44px;
  border-radius: 12px;
  display: grid;
  place-items: center;
  font-size: 20px;
  flex: none;
  background: var(--accent-soft);
  color: var(--accent);
}

.platform-icon.win svg {
  width: 21px;
  height: 21px;
}

.platform-title-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}

.platform-title-row h3 {
  margin: 0;
  font-size: 18px;
  font-weight: 700;
}

.platform-head small {
  color: var(--muted);
  font-size: 12.5px;
}

.recommend-pill,
.ready-pill,
.soon-pill {
  padding: 2px 9px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 700;
}

.recommend-pill {
  background: var(--accent);
  color: var(--on-accent);
}

.ready-pill {
  background: color-mix(in srgb, #588a69 18%, var(--surface));
  color: #487758;
}

.soon-pill {
  background: var(--page);
  border: 1px solid var(--line);
  color: var(--muted);
}

.platform-perks {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 7px;
  font-size: 13.5px;
  line-height: 1.55;
  color: var(--muted);
}

.platform-perks strong {
  color: var(--ink);
}

.win-download-buttons {
  margin-top: auto;
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
  gap: 10px;
}

.platform-bottom {
  margin-top: auto;
}

.dl-btn {
  width: 100%;
  padding: 11px 14px;
  border-radius: 12px;
  display: grid;
  gap: 2px;
  text-align: left;
  text-decoration: none;
  cursor: pointer;
  transition: transform 0.15s, border-color 0.15s, background 0.15s;
}

.dl-btn:hover:not(:disabled) {
  transform: translateY(-1px);
}

.dl-btn strong {
  font-size: 13.5px;
  font-weight: 700;
}

.dl-btn small {
  font-size: 11px;
  opacity: 0.85;
}

.dl-primary {
  border: 1px solid var(--accent);
  background: var(--accent);
  color: var(--on-accent);
}

.dl-outline {
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
}

.dl-outline:hover {
  border-color: var(--accent);
}

.dl-web {
  border: 1px solid color-mix(in srgb, var(--accent) 42%, var(--line));
  background: var(--accent-soft);
  color: var(--accent);
}

.upcoming-desc {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.68;
  color: var(--muted);
}

/* Footer */
.landing-footer {
  border-top: 1px solid var(--line);
  padding: 24px 0 32px;
  background: var(--sidebar);
}

.footer-inner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  font-size: 13px;
  color: var(--muted);
}

.footer-brand {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

.footer-brand strong {
  color: var(--ink);
  font-family: var(--font-journal);
  font-size: 16px;
}

.footer-links {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 16px;
}

.footer-links a,
.footer-links button {
  border: none;
  background: none;
  padding: 0;
  color: var(--muted);
  font-size: 13px;
  text-decoration: none;
  cursor: pointer;
}

.footer-links a:hover,
.footer-links button:hover {
  color: var(--accent);
}

@media (max-width: 920px) {
  .landing-nav-links {
    display: none;
  }
  .hero-grid,
  .feature-bento,
  .promise-grid,
  .landing-articles-grid,
  .platform-grid {
    grid-template-columns: minmax(0, 1fr);
  }
  .hero-stage {
    padding-right: 0;
  }
  .mock-floating-note {
    position: relative;
    right: auto;
    bottom: auto;
    width: 100%;
    margin-top: 12px;
  }
}
</style>
