import type { AppLocale } from './core.ts';

export interface PageSeoCopy {
  title: string;
  description: string;
  keywords: string[];
}

export interface LandingLocaleCopy {
  brandName: string;
  brandSub: string;
  brandMotto: string;
  suggestBanner: (targetName: string) => string;
  suggestAction: string;
  nav: {
    homeAria: string;
    guideAria: string;
    features: string;
    desktopMini: string;
    journal: string;
    downloads: string;
    privacy: string;
    themeLight: string;
    themeDark: string;
    themeLightTitle: string;
    themeDarkTitle: string;
    enterWorkspaceUser: (handle: string) => string;
    openWebApp: string;
  };
  hero: {
    eyebrow: string;
    titleMain: string;
    titleSub: string;
    desc: string;
    dlPreparing: string;
    dlWinTitle: string;
    dlWinSub: (version: string) => string;
    openWebTitle: string;
    openWebSub: string;
    dlPortable: string;
    otherPlatforms: string;
    setupPendingNotice: string;
    portablePendingNotice: string;
    networkFallbackNotice: string;
    tryWebNow: string;
  };
  demo: {
    stageAria: string;
    todayTitle: string;
    todayDateMeta: string;
    echoChip: string;
    habitTag: string;
    habitTitle: string;
    habitDone: string;
    habitTry: string;
    listHead: string;
    listProgress: (done: number, total: number) => string;
    importantBadge: string;
    tasks: [
      { title: string; tag: string },
      { title: string; tag: string },
      { title: string; tag: string },
    ];
    miniFocus: string;
    miniInput: string;
    miniCaption: string;
  };
  features: {
    kicker: string;
    heading: string;
    subheading: string;
    desktopBadge: string;
    cards: [
      { tag: string; title: string; descPrefix: string; codeSample: string; descSuffix: string; alt: string },
      { tag: string; title: string; descPrefix: string; codeSample: string; descSuffix: string; alt: string },
      { tag: string; title: string; desc: string; alt: string },
      { tag: string; title: string; desc: string; alt: string },
    ];
  };
  promises: {
    kicker: string;
    heading: string;
    subheading: string;
    items: [
      { pill: string; title: string; desc: string },
      { pill: string; title: string; desc: string },
      { pill: string; title: string; desc: string },
    ];
  };
  articlesPreview: {
    kicker: string;
    heading: string;
    viewAll: (count: number) => string;
    readingMins: (mins: number) => string;
    readArticle: string;
  };
  downloads: {
    kicker: string;
    heading: string;
    subheading: string;
    win: {
      title: string;
      badge: (version: string) => string;
      osNote: string;
      perks: [string, string, string];
      setupBtn: string;
      setupSub: (size: string) => string;
      setupDefaultSize: string;
      portableBtn: string;
      portableSub: (size: string) => string;
      portableDefaultSize: string;
      trustNote: string;
    };
    web: {
      title: string;
      badge: string;
      osNote: string;
      perks: [string, string, string];
      btn: string;
      sub: string;
    };
    mac: {
      title: string;
      badge: string;
      osNote: string;
      desc: string;
    };
    ios: {
      title: string;
      badge: string;
      osNote: string;
      desc: string;
    };
  };
  footer: {
    brandTitle: string;
    motto: string;
    workspace: string;
    articles: string;
    features: string;
    downloads: string;
    privacy: string;
    lightTheme: string;
    darkTheme: string;
  };
  editorial: {
    badge: string;
    homeLink: string;
    articlesLink: string;
    downloadsLink: string;
    openWebBtn: string;
    kicker: string;
    heading: string;
    lead: string;
    allCategory: string;
    categories: readonly [string, string, string, string];
    searchPlaceholder: string;
    searchAria: string;
    countLabel: (count: number) => string;
    readingTime: (mins: number) => string;
    publishedOn: (date: string) => string;
    readFull: string;
    takeawaysTitle: string;
    tocTitle: string;
    sidePromoSub: string;
    sidePromoDesc: string;
    sideDlWin: string;
    sideOpenWeb: string;
    ctaHeading: string;
    ctaDesc: string;
    ctaDlWin: string;
    ctaOpenWeb: string;
    relatedHeading: string;
    viewAllArticles: string;
    notFoundTitle: string;
    notFoundDesc: string;
    backToHub: string;
  };
  privacy: {
    kicker: string;
    heading: string;
    updatedAt: string;
    lead: string;
    sections: Array<{
      title: string;
      paragraphs: string[];
      bullets?: string[];
    }>;
  };
  seo: {
    home: PageSeoCopy;
    articles: PageSeoCopy;
    privacy: PageSeoCopy;
  };
}

export const MARKETING_COPY: Record<AppLocale, LandingLocaleCopy> = {
  'zh-CN': {
    brandName: '回响',
    brandSub: 'EchoTodo',
    brandMotto: '凡有所行，皆有回响',
    suggestBanner: (name) => `检测到你的系统语言为 ${name}，是否切换界面语言？`,
    suggestAction: '立即切换 →',
    nav: {
      homeAria: '回响 EchoTodo 首页',
      guideAria: '官网导览',
      features: '功能亮点',
      desktopMini: '桌面悬浮便签',
      journal: '手帐专栏',
      downloads: '客户端下载',
      privacy: '隐私承诺',
      themeLight: '☀ 晴日',
      themeDark: '☾ 星夜',
      themeLightTitle: '切换为晴日手帐（浅色）',
      themeDarkTitle: '切换为星夜海岸（深色）',
      enterWorkspaceUser: (h) => `进入工作区 (@${h})`,
      openWebApp: '打开网页版 →',
    },
    hero: {
      eyebrow: '手帐式待办 · 多端云同步 · 无惩罚温和陪伴',
      titleMain: '凡有所行，皆有回响',
      titleSub: '把琐碎日常，过成一页页踏实手帐。',
      desc: '记下事情，逐件完成。在海风与吉卜力式的手绘风景里从容排期、专注计时、组队打卡；不催促、不扣分、不监控屏幕，让每一件小事的落地都留下温暖的回响。',
      dlPreparing: '正在准备下载…',
      dlWinTitle: '下载 Windows 客户端',
      dlWinSub: (v) => `${v} · 安装版 Setup.exe（含桌面悬浮便签）`,
      openWebTitle: '✨ 直接打开网页版',
      openWebSub: '免安装即开即用 · 支持本机离线与云端同步',
      dlPortable: '📦 下载 Windows 绿色免安装便携版 (.zip)',
      otherPlatforms: '查看 macOS / iOS 多端状态 ↓',
      setupPendingNotice:
        'Windows 安装程序（Setup.exe）正在打包上传中，你也可以尝试绿色便携版，或直接打开免安装网页版体验全部功能。',
      portablePendingNotice:
        'Windows 绿色便携包（.zip）正在打包上传中，你可以先直接点击「打开网页版」免安装使用。',
      networkFallbackNotice: '暂时无法连接下载节点，你可以先直接打开网页版免安装使用。',
      tryWebNow: '立即体验网页版 →',
    },
    demo: {
      stageAria: '产品界面交互预览',
      todayTitle: '今天',
      todayDateMeta: '12月29日 · 农历十一月十八',
      echoChip: '✦ 昨日回响：先完成最重要的一件小事',
      habitTag: '今日打卡',
      habitTitle: '晨间阅读 20 分钟',
      habitDone: '已点亮',
      habitTry: '点我试试',
      listHead: '今日清单（可点击勾选体验）',
      listProgress: (d, t) => `${d} / ${t} 已完成`,
      importantBadge: '★ 重要',
      tasks: [
        { title: '整理本周产品迭代手帐', tag: '产品上线' },
        { title: '下午三点前确认桌面悬浮便签细节', tag: '产品上线' },
        { title: '傍晚散步二十分钟，买一束鲜花', tag: '生活' },
      ],
      miniFocus: '⏱ 21:45 · 专注推进中 ⏸',
      miniInput: '＋ 记一件事，回车加入今天',
      miniCaption: 'Windows 桌面端独享 · 右上角置顶悬浮便签',
    },
    features: {
      kicker: 'CORE EXPERIENCE',
      heading: '不止是清单，更是一本懂分寸的日常手帐',
      subheading: '围绕「记录 → 安排 → 专注 → 完成 → 回顾」打磨每一个高频细节，既顺手好用，又赏心悦目。',
      desktopBadge: 'Windows 客户端专属',
      cards: [
        {
          tag: '01 · 记录与排期',
          title: '自然口令快记，清单、四象限与农历月历自由切换',
          descPrefix: '输入 ',
          codeSample: '明天 准备周会材料 !',
          descSuffix:
            ' 自动识别排期与重要星标；支持跨天总任务与子步骤、四象限拖拽归类、带农历节日的迷你月历。前几天没顾上的逾期事项，一键即可温和顺延到今天。',
          alt: '随手快记与多维日程插画',
        },
        {
          tag: '02 · 桌面效率利器',
          title: '右上角置顶悬浮便签 + 全局快捷键快记',
          descPrefix:
            '写代码、看文档或开会时，一键把主窗口收进屏幕右上角化作半透明手帐便签：支持三档透明度切换、四边自由拉伸大小、',
          codeSample: 'Alt + Shift + E',
          descSuffix: ' 全局随时唤出快记、关闭自动常驻系统托盘。',
          alt: 'Windows 桌面端右上角悬浮便签',
        },
        {
          tag: '03 · 项目管事 · 打卡管习惯 · 小队管人',
          title: '个人轻项目管理，也能一键邀好友共创共练',
          desc: '内置产品上线、学习冲刺等手帐模板，同一批任务支持清单、三列看板、阶段路线图查看；既有公开打卡大厅同行点亮，也能用 6 位邀请码组建好友小队，共享协作项目或设定完工心愿奖励。',
          alt: '轻手帐项目管理与小队协作',
        },
        {
          tag: '04 · 专注与回响闭环',
          title: '手绘番茄钟陪伴，睡前一句话化作次日「昨日回响」',
          desc: '倒计时、正计时与温和娱乐预算并行，侧栏实时显示剩余时间；夜晚在横格信笺写下留给明天的一句话，次日清晨自动浮现在今天页顶图，达成目标还能导出精美手帐纪念卡 PNG。',
          alt: '手绘番茄钟与昨日回响',
        },
      ],
    },
    promises: {
      kicker: 'OUR PROMISE',
      heading: '克制而诚实的「三不原则」',
      subheading: '好的工具应该帮你卸下焦虑，而不是成为新的压力来源。',
      items: [
        {
          pill: '🌱 不惩罚中断',
          title: '延期不扣分，离开不衰败',
          desc: '生活总有忙乱的时候。断签不会清零惩罚，任务改期也不会出现刺眼的红色警告，只安静记录你每一次真实的推进与点亮。',
        },
        {
          pill: '🔒 不监控隐私',
          title: '不读屏幕，数据去留自由',
          desc: '娱乐预算仅做温和提醒，绝不监控进程或强制锁屏。未登录可纯本机离线使用并随时导入/导出 JSON 备份；登录后支持多端云同步。',
        },
        {
          pill: '🍃 不堆砌后台感',
          title: '保留纸笔手帐的呼吸感',
          desc: '拒绝冗杂的绩效报表与审批流，把项目、习惯、番茄钟与复盘收进温暖的纸张肌理与日夜手绘风景中。',
        },
      ],
    },
    articlesPreview: {
      kicker: 'ECHO JOURNAL',
      heading: '回响手帐专栏 · 效率与生活指南',
      viewAll: (n) => `阅读全部 ${n} 篇专栏文章 →`,
      readingMins: (m) => `${m} 分钟阅读`,
      readArticle: '阅读文章 →',
    },
    downloads: {
      kicker: 'GET ECHOTODO',
      heading: '选择趁手的方式，开启你的回响手帐',
      subheading: '同一云端账号下，桌面客户端与网页版项目、任务、习惯与小队进度自动同步。',
      win: {
        title: 'Windows 桌面版',
        badge: (v) => `主力推荐 · ${v}`,
        osNote: '支持 Windows 10 / 11 (64 位)',
        perks: [
          '✓ 独享右上角置顶悬浮便签（三档透明度 · 八向自由拉伸）',
          '✓ 全局快捷键 Alt + Shift + E 跨软件随时秒记',
          '✓ 系统托盘安静常驻，本机高速存储 + 云端实时同步',
        ],
        setupBtn: '⬇ 下载安装程序 (Setup.exe)',
        setupSub: (size) => `自动创建桌面快捷方式与卸载入口 · ${size}`,
        setupDefaultSize: '推荐日常使用',
        portableBtn: '📦 下载绿色便携版 (.zip)',
        portableSub: (size) => `免安装解压即用 · ${size}`,
        portableDefaultSize: '适合便携目录',
        trustNote: '纯净无捆绑、无后台监控进程；首次运行如遇系统提示点击“仍要运行”即可，也可选择免安装 .zip 便携包。',
      },
      web: {
        title: 'Web 网页版',
        badge: '即开即用',
        osNote: '电脑与手机现代浏览器均可访问',
        perks: [
          '✓ 无需下载安装，打开浏览器即可使用完整清单与番茄钟',
          '✓ 响应式布局，手机浏览器也能随时打勾与打卡',
          '✓ 未登录保存在当前浏览器，登录后与桌面端无缝同步',
        ],
        btn: '✨ 立即进入网页版 →',
        sub: '免注册本机即用 · 支持中 / EN / 日本語 / 한국어',
      },
      mac: {
        title: 'macOS 桌面版',
        badge: '敬请期待',
        osNote: 'Apple Silicon & Intel',
        desc: '基于同源跨平台桌面架构适配中，将带来原生菜单栏常驻、快捷键快记与置顶悬浮便签体验。现阶段可直接使用 Web 网页版。',
      },
      ios: {
        title: 'iOS 移动版',
        badge: '敬请期待',
        osNote: 'iPhone & iPad · 原生 SwiftUI',
        desc: '原生 SwiftUI 手帐客户端正在打磨签名与上架流程，掌上随时查看今日安排、一键习惯打卡与回响纪念册。',
      },
    },
    footer: {
      brandTitle: '回响 EchoTodo',
      motto: '· 凡有所行，皆有回响',
      workspace: '进入网页工作区',
      articles: '手帐专栏文章',
      features: '功能介绍',
      downloads: '客户端下载',
      privacy: '隐私说明',
      lightTheme: '浅色外观',
      darkTheme: '深色外观',
    },
    editorial: {
      badge: '手帐专栏',
      homeLink: '官网首页',
      articlesLink: '专栏文章',
      downloadsLink: '客户端下载',
      openWebBtn: '打开网页版 →',
      kicker: 'ECHO JOURNAL · 效率与生活方法论',
      heading: '回响手帐专栏',
      lead: '探讨不制造焦虑的日常秩序：如何用桌面悬浮便签、四象限日程、手绘番茄钟与睡前一句话复盘，把想做的事一件件稳稳落地。',
      allCategory: '全部',
      categories: ['桌面效率', '手帐方法', '项目与协作', '专注与复盘'],
      searchPlaceholder: '搜索文章或关键词（如：悬浮便签、四象限、考研、农历）…',
      searchAria: '搜索专栏文章',
      countLabel: (n) => `共收录 ${n} 篇原创指南`,
      readingTime: (m) => `阅读约 ${m} 分钟`,
      publishedOn: (d) => `发布于 ${d}`,
      readFull: '阅读全文 →',
      takeawaysTitle: '✦ 核心要点速览',
      tocTitle: '本文目录',
      sidePromoSub: '记下事情，逐件完成',
      sidePromoDesc: '不催促、不扣分的手帐式待办工具，支持 Windows 右上角悬浮便签与多端云同步。',
      sideDlWin: '下载 Windows 版',
      sideOpenWeb: '免安装打开网页版 →',
      ctaHeading: '准备好开启自己的回响手帐了吗？',
      ctaDesc: '支持 Windows 桌面置顶悬浮便签客户端与免安装 Web 网页版，同一账号实时云同步。',
      ctaDlWin: '⬇ 下载 Windows 客户端',
      ctaOpenWeb: '✨ 直接进入网页版',
      relatedHeading: '继续阅读',
      viewAllArticles: '查看全部专栏文章 →',
      notFoundTitle: '未找到这篇文章',
      notFoundDesc: '文章链接可能已调整，你可以返回专栏目录浏览全部手帐效率指南。',
      backToHub: '浏览全部专栏文章 →',
    },
    privacy: {
      kicker: 'PRIVACY & DATA OWNERSHIP',
      heading: '隐私与数据安全说明',
      updatedAt: '最后更新：2026-12-29',
      lead: '回响（EchoTodo）是一款为你个人与小团队服务的温和待办工具。我们坚守极简数据收集原则：不监控屏幕、不植入广告追踪器，你的每一条记录都归你自己所有。',
      sections: [
        {
          title: '1. 免注册离线优先（Local-First）',
          paragraphs: [
            '当你未登录账号时，所有项目、任务、习惯打卡、番茄钟记录与每日一句仅保存在你当前设备的浏览器本地存储（IndexedDB / LocalStorage）或桌面端本机数据目录中，不会上传到任何服务器。',
          ],
        },
        {
          title: '2. 云端同步与账号信息',
          paragraphs: [
            '当你主动注册并登录云端账号时，我们仅存储用于多端同步与小队协作所必需的最小数据：用户名（无需绑定手机号或真实姓名）、经单向加密哈希（bcrypt）保护的密码，以及你创建的项目、任务、打卡与回顾笔记。',
          ],
        },
        {
          title: '3. 绝不监控屏幕、进程或浏览记录',
          paragraphs: [
            '即使你开启了「每日娱乐时间预算」或使用 Windows 桌面客户端，回响也只会根据你在应用内主动开启的计时器累计时长，绝不会读取后台进程列表、浏览器历史、剪切板或截取你的屏幕。',
          ],
        },
        {
          title: '4. 数据自由导出与备份',
          paragraphs: [
            '你随时可以在「设置与账号」中一键将完整工作区导出为标准可读的 JSON 备份文件，也可以随时导入恢复（导入前系统会自动为你保留旧数据备份），没有任何平台锁定。',
          ],
        },
      ],
    },
    seo: {
      home: {
        title: '回响 EchoTodo - 手帐式待办清单、桌面悬浮便签、番茄钟与习惯打卡工具',
        description:
          '回响（EchoTodo），凡有所行，皆有回响。一款不催促、不惩罚的温和手帐待办与项目管理工具，支持 Windows 桌面右上角置顶悬浮便签、四象限日程、手绘番茄钟、习惯打卡与多端云同步。',
        keywords: [
          '回响',
          'EchoTodo',
          '待办清单',
          'Todo软件',
          'Windows桌面悬浮便签',
          '手帐待办',
          '四象限时间管理',
          '番茄钟',
          '习惯打卡',
          '轻量项目管理',
        ],
      },
      articles: {
        title: '回响手帐专栏 - 待办清单、桌面悬浮便签与温和效率指南 | 回响 EchoTodo',
        description:
          '回响（EchoTodo）手帐效率专栏：分享 Windows 桌面右上角悬浮便签、不惩罚习惯打卡、四象限与看板项目管理、番茄钟专注与睡前复盘方法。',
        keywords: ['待办清单指南', '桌面悬浮便签教程', '手帐式时间管理', '四象限工作法', '番茄工作法复盘'],
      },
      privacy: {
        title: '隐私与数据安全说明 | 回响 EchoTodo',
        description: '回响 EchoTodo 隐私政策：免注册本机可用、不监控屏幕与进程、无广告追踪、随时自由导出 JSON 备份。',
        keywords: ['EchoTodo隐私政策', '本地优先待办软件', 'JSON备份待办清单'],
      },
    },
  },

  en: {
    brandName: 'EchoTodo',
    brandSub: 'Cozy Journal',
    brandMotto: 'Every action leaves an echo.',
    suggestBanner: (name) => `Your browser is set to ${name}. Switch interface language?`,
    suggestAction: 'Switch now →',
    nav: {
      homeAria: 'EchoTodo Home',
      guideAria: 'Site navigation',
      features: 'Features',
      desktopMini: 'Floating Sticky Note',
      journal: 'Journal Guides',
      downloads: 'Download',
      privacy: 'Privacy',
      themeLight: '☀ Daylight',
      themeDark: '☾ Starry Night',
      themeLightTitle: 'Switch to warm daylight theme',
      themeDarkTitle: 'Switch to starry coast dark theme',
      enterWorkspaceUser: (h) => `Open Workspace (@${h})`,
      openWebApp: 'Open Web App →',
    },
    hero: {
      eyebrow: 'Cozy Journal Todo · Offline-First & Cloud Sync · Zero Streak Guilt',
      titleMain: 'Every action leaves an echo.',
      titleSub: 'Turn busy days into calm, tangible pages.',
      desc: 'Write it down, finish one by one. Plan tasks, run hand-drawn Pomodoro sessions, and build habits with friends inside a warm Ghibli-inspired coastal journal — no streak punishment, no red overdue guilt, and zero screen surveillance.',
      dlPreparing: 'Preparing download…',
      dlWinTitle: 'Download for Windows',
      dlWinSub: (v) => `${v} · Setup.exe (with Always-on-Top Sticky Note)`,
      openWebTitle: '✨ Launch Web App Instantly',
      openWebSub: 'No sign-up or install needed · Local-first + optional cloud sync',
      dlPortable: '📦 Download Portable Windows .zip (No Install)',
      otherPlatforms: 'See macOS / iOS roadmap ↓',
      setupPendingNotice:
        'The Windows installer (Setup.exe) is currently being packaged. Try the Portable .zip or launch the Web App right away with full features.',
      portablePendingNotice:
        'The Portable Windows (.zip) package is uploading. You can launch the Web App immediately without installing.',
      networkFallbackNotice: 'Download server is temporarily unreachable. Launch the instant Web App while we reconnect.',
      tryWebNow: 'Open Web App now →',
    },
    demo: {
      stageAria: 'Interactive product preview',
      todayTitle: 'Today',
      todayDateMeta: 'Tue, Dec 29 · Coastal Journal',
      echoChip: "✦ Yesterday's Echo: Start with the smallest meaningful step",
      habitTag: 'Daily Habit',
      habitTitle: 'Morning reading · 20 mins',
      habitDone: 'Checked in!',
      habitTry: 'Click to try',
      listHead: "Today's Tasks (Click to check off)",
      listProgress: (d, t) => `${d} / ${t} done`,
      importantBadge: '★ Priority',
      tasks: [
        { title: 'Outline weekly product release notes', tag: 'Launch' },
        { title: 'Polish top-right floating sticky note UX', tag: 'Launch' },
        { title: 'Evening 20-min walk & pick up fresh flowers', tag: 'Life' },
      ],
      miniFocus: '⏱ 21:45 · Focusing ⏸',
      miniInput: '＋ Jot a task, press Enter for Today',
      miniCaption: 'Windows Exclusive · Top-Right Translucent Sticky Note',
    },
    features: {
      kicker: 'CORE EXPERIENCE',
      heading: 'More than a checklist — a calm workspace that respects your pace',
      subheading: 'Crafted around Capture → Plan → Focus → Finish → Reflect, blending tactile paper warmth with effortless speed.',
      desktopBadge: 'Windows Desktop Exclusive',
      cards: [
        {
          tag: '01 · Capture & Plan',
          title: 'Natural shorthand capture, Eisenhower Matrix & gentle overdue reschedule',
          descPrefix: 'Type ',
          codeSample: 'tomorrow Draft release memo !',
          descSuffix:
            ' to schedule and star in one keystroke. Switch freely between list view, drag-and-drop 4-quadrant matrix, and monthly calendar — or roll unfinished tasks into Today with a single gentle click.',
          alt: 'Quick capture and multi-view planning illustration',
        },
        {
          tag: '02 · Desktop Superpower',
          title: 'Top-right Always-on-Top Sticky Note + Global Hotkey',
          descPrefix:
            'While coding, reading docs, or on calls, collapse EchoTodo into a sleek translucent sticky note pinned to the top-right corner: 3 opacity levels, 8-edge free resizing, ',
          codeSample: 'Alt + Shift + E',
          descSuffix: ' global capture from anywhere, and quiet system tray residency.',
          alt: 'Windows top-right translucent floating sticky note',
        },
        {
          tag: '03 · Projects · Habits · Squads',
          title: 'Lightweight personal projects & 6-digit invite squads',
          desc: 'View the same tasks as a checklist, 3-column Kanban board, or milestone roadmap. Join public Habit Hall routines or share a 6-character code with study buddies and teammates to co-track tasks and milestone rewards.',
          alt: 'Lightweight Kanban projects and squad collaboration',
        },
        {
          tag: '04 · Focus & Nightly Echo',
          title: "Hand-drawn Pomodoro timer & nightly 1-line note that greets you tomorrow",
          desc: "Countdown, count-up stopwatch, and a gentle leisure budget live alongside your tasks. Jot a single sentence on lined stationery before bed, and see it resurface as 'Yesterday's Echo' on tomorrow morning's banner.",
          alt: "Hand-drawn Pomodoro timer and Yesterday's Echo",
        },
      ],
    },
    promises: {
      kicker: 'OUR PROMISE',
      heading: 'Three gentle rules against productivity burnout',
      subheading: 'Your todo app should quiet mental clutter — never become another source of guilt.',
      items: [
        {
          pill: '🌱 Zero Streak Punishment',
          title: 'No broken-streak resets, no angry red badges',
          desc: 'Life happens. Missing a day never wipes out your habit history, and rescheduling tasks never scolds you — every genuine step forward counts.',
        },
        {
          pill: '🔒 Privacy & Offline First',
          title: 'Zero screen tracking, full JSON portability',
          desc: 'Use EchoTodo 100% offline without an account and export/import clean JSON backups anytime. Sign in with just a username (no phone number required) when you want cloud sync.',
        },
        {
          pill: '🍃 No Enterprise Bloat',
          title: 'Paper-and-ink calm instead of corporate dashboards',
          desc: 'No noisy burndown charts or rigid ticket workflows — just warm stationery textures, hand-painted day/night coastal scenes, and crisp focus.',
        },
      ],
    },
    articlesPreview: {
      kicker: 'ECHO JOURNAL',
      heading: 'Cozy Productivity Guides & Workflows',
      viewAll: (n) => `Read all ${n} guides →`,
      readingMins: (m) => `${m} min read`,
      readArticle: 'Read guide →',
    },
    downloads: {
      kicker: 'GET ECHOTODO',
      heading: 'Pick your favorite way to start your EchoTodo journal',
      subheading: 'Sync projects, tasks, habits, and squads seamlessly between Windows Desktop and the Web.',
      win: {
        title: 'Windows Desktop',
        badge: (v) => `Recommended · ${v}`,
        osNote: 'Windows 10 / 11 (64-bit)',
        perks: [
          '✓ Exclusive top-right Always-on-Top Sticky Note (3 opacity steps · free resize)',
          '✓ Global Alt + Shift + E quick-capture shortcut across any app',
          '✓ Quiet system tray residency, instant local SQLite/JSON + cloud sync',
        ],
        setupBtn: '⬇ Download Installer (Setup.exe)',
        setupSub: (size) => `Creates desktop shortcut & uninstaller · ${size}`,
        setupDefaultSize: 'Best for daily use',
        portableBtn: '📦 Download Portable (.zip)',
        portableSub: (size) => `Unzip & run anywhere, zero registry changes · ${size}`,
        portableDefaultSize: 'Zero-install portable',
        trustNote: '100% ad-free, no background telemetry or screen monitoring. Also available as a zero-install Portable .zip.',
      },
      web: {
        title: 'Web App',
        badge: 'Instant Access',
        osNote: 'Works on desktop & mobile browsers (Chrome, Edge, Safari, Firefox)',
        perks: [
          '✓ Zero install, zero sign-up required to start planning immediately',
          '✓ Responsive layout for checking off tasks & habits on mobile',
          '✓ Saves locally in your browser or syncs with Desktop when signed in',
        ],
        btn: '✨ Open Web App Now →',
        sub: 'Supports English · 简体中文 · 日本語 · 한국어',
      },
      mac: {
        title: 'macOS Desktop',
        badge: 'Coming Soon',
        osNote: 'Apple Silicon & Intel',
        desc: 'Native menu-bar quick capture and floating sticky note mode for macOS are in active development. Use the full-featured Web App on Mac today.',
      },
      ios: {
        title: 'iOS App',
        badge: 'Coming Soon',
        osNote: 'iPhone & iPad · Native SwiftUI',
        desc: 'Our native SwiftUI companion for checking today’s agenda, one-tap habit check-ins, and Echo Cards on the go is preparing for App Store release.',
      },
    },
    footer: {
      brandTitle: 'EchoTodo',
      motto: '· Every action leaves an echo.',
      workspace: 'Open Web Workspace',
      articles: 'Productivity Guides',
      features: 'Features',
      downloads: 'Download',
      privacy: 'Privacy Policy',
      lightTheme: 'Light Mode',
      darkTheme: 'Dark Mode',
    },
    editorial: {
      badge: 'Journal',
      homeLink: 'Home',
      articlesLink: 'Guides',
      downloadsLink: 'Download',
      openWebBtn: 'Open Web App →',
      kicker: 'ECHO JOURNAL · COZY PRODUCTIVITY GUIDES',
      heading: 'EchoTodo Journal',
      lead: 'Practical, low-anxiety workflows for getting real work done: Windows floating sticky notes, non-punitive habit tracking, Eisenhower Matrix planning, and 30-second nightly reviews.',
      allCategory: 'All',
      categories: ['Desktop Workflow', 'Journal Methods', 'Projects & Squads', 'Focus & Review'],
      searchPlaceholder: 'Search guides (e.g. sticky note, Eisenhower, Pomodoro, habits)…',
      searchAria: 'Search guides',
      countLabel: (n) => `${n} original guides`,
      readingTime: (m) => `${m} min read`,
      publishedOn: (d) => `Published ${d}`,
      readFull: 'Read full guide →',
      takeawaysTitle: '✦ Key Takeaways',
      tocTitle: 'On this page',
      sidePromoSub: 'Write it down, finish one by one',
      sidePromoDesc: 'A calm, non-punitive todo & habit journal with a Windows top-right sticky note and cloud sync.',
      sideDlWin: 'Download for Windows',
      sideOpenWeb: 'Launch Web App →',
      ctaHeading: 'Ready to try a calmer daily workflow?',
      ctaDesc: 'Free on Windows Desktop (with Always-on-Top Sticky Note) and instant Web App — no sign-up required.',
      ctaDlWin: '⬇ Download for Windows',
      ctaOpenWeb: '✨ Open Web App',
      relatedHeading: 'Continue Reading',
      viewAllArticles: 'View all guides →',
      notFoundTitle: 'Article not found',
      notFoundDesc: 'This guide may have moved. Browse all cozy productivity guides in the EchoTodo Journal.',
      backToHub: 'Browse all guides →',
    },
    privacy: {
      kicker: 'PRIVACY & DATA OWNERSHIP',
      heading: 'Privacy & Data Ownership Policy',
      updatedAt: 'Last updated: December 29, 2026',
      lead: 'EchoTodo is built for calm personal and small-team focus. We collect the absolute minimum data required, never monitor your screen or apps, run zero ad trackers, and give you full JSON export freedom.',
      sections: [
        {
          title: '1. Offline-First, No Account Required',
          paragraphs: [
            'You can use EchoTodo without creating an account. In guest/local mode, your projects, tasks, habits, Pomodoro logs, and daily review notes stay strictly inside your local browser storage (IndexedDB / LocalStorage) or local desktop directory.',
          ],
        },
        {
          title: '2. Optional Cloud Sync & Minimal Account Data',
          paragraphs: [
            'If you choose to register for multi-device sync and squad collaboration, you only pick a username and password (hashed with bcrypt) — no phone number, SMS verification, or real-name profile is required.',
          ],
        },
        {
          title: '3. Zero Screen, Process, or Activity Surveillance',
          paragraphs: [
            'Even when you use our optional Daily Leisure Budget or the Windows desktop client, EchoTodo only counts timers you explicitly start inside the app. We never inspect running processes, browser history, keystrokes, clipboard, or screenshots.',
          ],
        },
        {
          title: '4. Open JSON Export & Backup Freedom',
          paragraphs: [
            'Your data is never locked in. Export your entire workspace as a clean, human-readable JSON file at any time from Settings, and import backups safely with automatic pre-import snapshots.',
          ],
        },
      ],
    },
    seo: {
      home: {
        title: 'EchoTodo - Cozy Todo List, Windows Always-on-Top Sticky Note, Pomodoro & Habit Tracker',
        description:
          'EchoTodo: Write it down, finish one by one. A calm, non-punitive journal todo & lightweight project manager with a translucent Windows top-right floating sticky note, Eisenhower Matrix, Pomodoro timer, and offline-first sync.',
        keywords: [
          'EchoTodo',
          'todo list app',
          'Windows always on top sticky note',
          'floating desktop todo widget',
          'cozy productivity app',
          'non-punitive habit tracker',
          'Eisenhower matrix todo',
          'Pomodoro journal app',
        ],
      },
      articles: {
        title: 'EchoTodo Journal - Cozy Productivity, Windows Sticky Note & Non-Punitive Habit Guides',
        description:
          'Practical guides on translucent Windows desktop sticky notes, streak-free habit tracking, Eisenhower Matrix & Kanban planning, and 30-second nightly reviews.',
        keywords: ['Windows sticky note todo guide', 'cozy productivity', 'non-punitive habit tracker', 'Eisenhower matrix workflow'],
      },
      privacy: {
        title: 'Privacy & Data Ownership Policy | EchoTodo',
        description: 'EchoTodo privacy policy: offline-first without sign-up, zero screen monitoring, no ad trackers, and full JSON export.',
        keywords: ['EchoTodo privacy policy', 'offline first todo app', 'private todo list'],
      },
    },
  },

  ja: {
    brandName: 'EchoTodo',
    brandSub: '手帳式ToDo',
    brandMotto: '日々の歩みに、やさしい響きを。',
    suggestBanner: (name) => `お使いのブラウザ言語（${name}）に合わせて表示言語を切り替えますか？`,
    suggestAction: '日本語に切り替える →',
    nav: {
      homeAria: 'EchoTodo ホーム',
      guideAria: 'サイトナビゲーション',
      features: '機能紹介',
      desktopMini: 'デスクトップ付箋',
      journal: '手帳コラム',
      downloads: 'ダウンロード',
      privacy: 'プライバシー',
      themeLight: '☀ 昼の手帳',
      themeDark: '☾ 星夜の海辺',
      themeLightTitle: 'ライトモードに切り替え',
      themeDarkTitle: 'ダークモードに切り替え',
      enterWorkspaceUser: (h) => `ワークスペースへ (@${h})`,
      openWebApp: 'Web版を開く →',
    },
    hero: {
      eyebrow: '手帳式タスク管理 · オフライン対応＆クラウド同期 · 自分を責めない習慣記録',
      titleMain: '日々の歩みに、やさしい響きを。',
      titleSub: '忙しい毎日を、1ページずつ心地よい手帳に。',
      desc: '書き留めて、ひとつずつ。海風と手描きイラストの穏やかな画面で、予定整理・ポモドーロ集中・仲間との習慣チェックイン。連続記録リセットのプレッシャーも画面監視もありません。',
      dlPreparing: 'ダウンロードを準備中…',
      dlWinTitle: 'Windows版をダウンロード',
      dlWinSub: (v) => `${v} · インストーラー Setup.exe（右上常駐付箋モード搭載）`,
      openWebTitle: '✨ インストール不要でWeb版を開く',
      openWebSub: '登録なしで今すぐ使える · ローカル保存＆クラウド同期対応',
      dlPortable: '📦 ポータブル版 Windows (.zip・解凍してすぐ使える)',
      otherPlatforms: 'macOS / iOS 対応状況を見る ↓',
      setupPendingNotice:
        'Windows インストーラー（Setup.exe）を準備中です。ポータブル版（.zip）またはインストール不要のWeb版をすぐにご利用いただけます。',
      portablePendingNotice:
        'ポータブル版（.zip）を更新中です。まずはインストール不要のWeb版をお試しください。',
      networkFallbackNotice: 'ダウンロードサーバーに接続できませんでした。インストール不要のWeb版をすぐにご利用いただけます。',
      tryWebNow: '今すぐWeb版を使う →',
    },
    demo: {
      stageAria: 'アプリのインタラクティブプレビュー',
      todayTitle: '今日',
      todayDateMeta: '12月29日(火) · 海辺の手帳',
      echoChip: '✦ 昨日の響き：いちばん大切な小さな一歩から始める',
      habitTag: '今日の習慣',
      habitTitle: '朝の読書 20分',
      habitDone: '達成！',
      habitTry: 'クリックして体験',
      listHead: '今日のリスト（クリックでチェック体験）',
      listProgress: (d, t) => `${d} / ${t} 完了`,
      importantBadge: '★ 重要',
      tasks: [
        { title: '今週のプロダクト更新メモを整理する', tag: 'リリース準備' },
        { title: '15時までにデスクトップ付箋の表示を確認', tag: 'リリース準備' },
        { title: '夕方に20分散歩して、季節の花を買う', tag: '暮らし' },
      ],
      miniFocus: '⏱ 21:45 · 集中タイマー実行中 ⏸',
      miniInput: '＋ タスクを入力、Enterで今日に追加',
      miniCaption: 'Windows版限定 · 画面右上に常駐する半透明「付箋モード」',
    },
    features: {
      kicker: 'CORE EXPERIENCE',
      heading: 'ただのToDoリストではなく、心に余白をつくるデジタル手帳',
      subheading: '「書き留める → 整える → 集中する → 終える → 振り返る」の自然な流れを丁寧に磨きました。',
      desktopBadge: 'Windowsデスクトップ版限定',
      cards: [
        {
          tag: '01 · 素早い記録と整理',
          title: '自然なショートカット入力、4象限マトリクス、ワンクリック順延',
          descPrefix: '入力欄に ',
          codeSample: '明日 定例ミーティング資料 !',
          descSuffix:
            ' と打つだけで日付と重要マークを自動認識。リスト・重要×緊急の4象限ドラッグ・月間カレンダーを自在に切り替えられ、やり残した予定もワンクリックで穏やかに今日へ移せます。',
          alt: '素早いメモと4象限スケジュール管理',
        },
        {
          tag: '02 · デスクトップ作業の相棒',
          title: '右上に常駐する半透明「付箋モード」＋ グローバルショートカット',
          descPrefix:
            'コーディングや資料作成、オンライン会議中も、ワンクリックで画面右上の半透明ふせんに縮小。3段階の透明度調整・自由なサイズ変更・',
          codeSample: 'Alt + Shift + E',
          descSuffix: ' でどのアプリからでも瞬時にメモでき、タスクトレイに静かに常駐します。',
          alt: 'Windowsデスクトップ右上常駐の半透明付箋ToDo',
        },
        {
          tag: '03 · プロジェクト・習慣・チーム',
          title: '個人の軽量プロジェクト管理から、6桁招待コードの仲間チームまで',
          desc: '同じタスク群をリスト・3列カンバン・ロードマップで表示。公開ハビットホールでゆるく一緒に続けたり、6桁コードで友人や勉強仲間と小隊を組んで共同タスクやご褒美目標を共有できます。',
          alt: 'カンバン方式のプロジェクト管理とチーム習慣',
        },
        {
          tag: '04 · 集中と「昨日の響き」',
          title: '手描きポモドーロタイマーと、翌朝に届く寝る前1行メモ',
          desc: 'カウントダウン・ストップウォッチ・優しい娯楽時間目安を搭載。夜に便箋へ書き留めた「明日へのひとこと」が、翌朝の今日ページ上部に『昨日の響き』として静かに浮かび上がります。',
          alt: '手描きポモドーロタイマーと1行振り返り',
        },
      ],
    },
    promises: {
      kicker: 'OUR PROMISE',
      heading: '焦りを生まないための「3つの約束」',
      subheading: 'タスク管理ツールはプレッシャーを与えるものではなく、心を軽くするための道具であるべきです。',
      items: [
        {
          pill: '🌱 途切れても罰しない',
          title: 'ストリーク初期化なし・赤い警告なし',
          desc: '忙しい日があっても連続記録がゼロに戻ることはありません。積み上げた回数だけを静かに記録し、いつでも気持ちよく再開できます。',
        },
        {
          pill: '🔒 プライバシーとデータ自由',
          title: '画面監視ゼロ・JSONバックアップ出力',
          desc: '別アプリの監視や強制ブロックは一切行いません。ログイン不要でローカル保存でき、いつでも標準JSON形式でエクスポート・復元可能です。',
        },
        {
          pill: '🍃 管理画面らしさを排除',
          title: '紙の手帳のような温もりと呼吸感',
          desc: '無機質な業務管理ツールではなく、紙の質感と昼夜で移ろう海辺のイラストの中で落ち着いて予定と向き合えます。',
        },
      ],
    },
    articlesPreview: {
      kicker: 'ECHO JOURNAL',
      heading: '手帳コラム · 心地よいタスク管理と習慣化のヒント',
      viewAll: (n) => `すべての記事（${n}本）を読む →`,
      readingMins: (m) => `約${m}分で読めます`,
      readArticle: '記事を読む →',
    },
    downloads: {
      kicker: 'GET ECHOTODO',
      heading: 'あなたのスタイルに合わせて EchoTodo を始めましょう',
      subheading: '同じクラウドアカウントでログインすれば、Windows版とWeb版でタスクや習慣が自動同期されます。',
      win: {
        title: 'Windows デスクトップ版',
        badge: (v) => `おすすめ · ${v}`,
        osNote: 'Windows 10 / 11 (64-bit) 対応',
        perks: [
          '✓ 画面右上に常駐する半透明「付箋モード」（3段階透過・自由リサイズ）',
          '✓ Alt + Shift + E で作業を止めずにどこからでも即メモ',
          '✓ タスクトレイ常駐・高速ローカル保存＋クラウド同期',
        ],
        setupBtn: '⬇ インストーラーをダウンロード (Setup.exe)',
        setupSub: (size) => `ショートカット自動作成 · ${size}`,
        setupDefaultSize: '通常利用におすすめ',
        portableBtn: '📦 ポータブル版をダウンロード (.zip)',
        portableSub: (size) => `インストール不要・解凍してすぐ起動 · ${size}`,
        portableDefaultSize: 'USBや任意フォルダに最適',
        trustNote: '広告・バンドルソフト・バックグラウンド監視なし。インストール不要のポータブル .zip 版も選べます。',
      },
      web: {
        title: 'Web ブラウザ版',
        badge: 'インストール不要',
        osNote: 'PC・スマートフォンの主要ブラウザで利用可能',
        perks: [
          '✓ アカウント登録不要、開いた瞬間から全機能をお試し可能',
          '✓ スマホのブラウザからも外出先でタスク確認＆習慣チェック',
          '✓ ブラウザ内保存にも、Windows版とのクラウド同期にも対応',
        ],
        btn: '✨ 今すぐWeb版を開く →',
        sub: '日本語 · English · 简体中文 · 한국어 対応',
      },
      mac: {
        title: 'macOS デスクトップ版',
        badge: '近日公開',
        osNote: 'Apple Silicon & Intel',
        desc: 'メニューバー常駐と右上付箋モードを備えたmacOSネイティブ版を開発中です。現在はMacのブラウザからWeb版を快適にご利用いただけます。',
      },
      ios: {
        title: 'iOS モバイル版',
        badge: '近日公開',
        osNote: 'iPhone & iPad · SwiftUI ネイティブ',
        desc: 'SwiftUI製のiOSアプリを準備中です。外出先での予定確認やワンタップ習慣チェックインに対応予定です。',
      },
    },
    footer: {
      brandTitle: 'EchoTodo',
      motto: '· 日々の歩みに、やさしい響きを。',
      workspace: 'Webワークスペース',
      articles: '手帳コラム',
      features: '機能紹介',
      downloads: 'ダウンロード',
      privacy: 'プライバシーポリシー',
      lightTheme: 'ライト外観',
      darkTheme: 'ダーク外観',
    },
    editorial: {
      badge: '手帳コラム',
      homeLink: 'ホーム',
      articlesLink: 'コラム一覧',
      downloadsLink: 'ダウンロード',
      openWebBtn: 'Web版を開く →',
      kicker: 'ECHO JOURNAL · 焦らないタスク管理と手帳術',
      heading: 'EchoTodo 手帳コラム',
      lead: 'デスクトップ右上の半透明付箋ToDo、挫折しない習慣トラッカー、4象限マトリクス、寝る前30秒の1行振り返りなど、無理なく続く仕事と暮らしの整え方を紹介します。',
      allCategory: 'すべて',
      categories: ['デスクトップ仕事術', '手帳メソッド', 'プロジェクト＆仲間', '集中と振り返り'],
      searchPlaceholder: 'キーワードで記事を検索（例：付箋、ポモドーロ、4象限、習慣）…',
      searchAria: '記事を検索',
      countLabel: (n) => `全 ${n} 本のオリジナルガイド`,
      readingTime: (m) => `読了目安 ${m}分`,
      publishedOn: (d) => `${d} 公開`,
      readFull: '続きを読む →',
      takeawaysTitle: '✦ この記事のポイント',
      tocTitle: '目次',
      sidePromoSub: '書き留めて、ひとつずつ',
      sidePromoDesc: '自分を責めない手帳式ToDo＆習慣アプリ。Windows右上付箋モードとクラウド同期に対応。',
      sideDlWin: 'Windows版を入手',
      sideOpenWeb: '登録不要でWeb版を開く →',
      ctaHeading: '心地よいデジタル手帳を今日から始めませんか？',
      ctaDesc: 'Windowsデスクトップ版（右上常駐付箋モード付き）とインストール不要のWeb版を無料で利用できます。',
      ctaDlWin: '⬇ Windows版をダウンロード',
      ctaOpenWeb: '✨ Web版を今すぐ開く',
      relatedHeading: 'あわせて読みたい',
      viewAllArticles: 'コラム一覧を見る →',
      notFoundTitle: '記事が見つかりませんでした',
      notFoundDesc: 'お探しの記事は移動した可能性があります。コラム一覧からすべてのガイドをご覧いただけます。',
      backToHub: 'コラム一覧へ戻る →',
    },
    privacy: {
      kicker: 'PRIVACY & DATA OWNERSHIP',
      heading: 'プライバシーとデータ保護について',
      updatedAt: '最終更新日：2026年12月29日',
      lead: 'EchoTodoは、個人や少人数チームが安心して使える手帳式タスク管理ツールです。画面監視や広告トラッキングを一切行わず、データの所有権は常にユーザーご自身にあります。',
      sections: [
        {
          title: '1. アカウント登録不要・ローカルファースト',
          paragraphs: [
            '未ログインのまま使う場合、プロジェクト・タスク・習慣記録・ポモドーロ履歴・振り返りメモはお使いのブラウザまたはPC内のローカル領域にのみ保存され、外部サーバーへ送信されません。',
          ],
        },
        {
          title: '2. クラウド同期と最小限のアカウント情報',
          paragraphs: [
            '複数端末での同期やチーム機能のために登録する場合も、必要なのはユーザー名と暗号化（bcrypt）されたパスワードのみです。電話番号やSMS認証、実名の登録は不要です。',
          ],
        },
        {
          title: '3. 画面・プロセス・閲覧履歴の監視ゼロ',
          paragraphs: [
            '「1日の娯楽時間目安」やWindowsデスクトップ版を利用しても、アプリ内で手動開始したタイマー時間のみを記録します。起動中の他アプリやブラウザ履歴、画面キャプチャを取得することは一切ありません。',
          ],
        },
        {
          title: '4. JSON形式での自由なバックアップ出力',
          paragraphs: [
            '「設定とアカウント」画面から、いつでも全データを標準的なJSONファイルとしてエクスポート・復元できます。データの囲い込みはありません。',
          ],
        },
      ],
    },
    seo: {
      home: {
        title: 'EchoTodo - 手帳式ToDoリスト・Windowsデスクトップ右上常駐付箋・ポモドーロ＆習慣トラッカー',
        description:
          'EchoTodo（エコートゥードゥー）：書き留めて、ひとつずつ。Windows画面右上に常駐する半透明付箋ToDo、4象限マトリクス、手描きポモドーロタイマー、途切れてもリセットされない優しい習慣トラッカー。',
        keywords: [
          'EchoTodo',
          'ToDoリスト アプリ',
          'Windows デスクトップ 付箋 ToDo',
          '常に手前に表示 タスク管理',
          '手帳式 タスク管理',
          '習慣トラッカー',
          'ポモドーロタイマー',
          'アイゼンハワーマトリクス',
        ],
      },
      articles: {
        title: 'EchoTodo 手帳コラム - Windows付箋ToDo・挫折しない習慣化・ポモドーロ活用ガイド',
        description:
          'Windowsデスクトップ右上の半透明付箋ToDo、連続記録に縛られない習慣管理、4象限＆カンバン整理術、寝る前30秒の1行振り返りメソッドを解説。',
        keywords: ['Windows 付箋 ToDo', 'タスク管理 コツ', '習慣化 アプリ', 'ポモドーロ 振り返り'],
      },
      privacy: {
        title: 'プライバシーポリシー・データ保護 | EchoTodo',
        description: 'EchoTodoのプライバシー方針：登録不要のローカル利用、画面監視ゼロ、広告追跡なし、いつでもJSONエクスポート可能。',
        keywords: ['EchoTodo プライバシー', 'オフライン ToDoアプリ', '安全なタスク管理'],
      },
    },
  },

  ko: {
    brandName: 'EchoTodo',
    brandSub: '다이어리 투두',
    brandMotto: '작은 실천마다 따뜻한 울림이 남습니다.',
    suggestBanner: (name) => `브라우저 언어(${name})에 맞춰 인터페이스 언어를 전환할까요?`,
    suggestAction: '한국어로 전환 →',
    nav: {
      homeAria: 'EchoTodo 홈',
      guideAria: '사이트 내비게이션',
      features: '주요 기능',
      desktopMini: '바탕화면 스티커 메모',
      journal: '다이어리 칼럼',
      downloads: '다운로드',
      privacy: '개인정보 보호',
      themeLight: '☀ 맑은 낮',
      themeDark: '☾ 별빛 해변',
      themeLightTitle: '라이트 모드로 전환',
      themeDarkTitle: '다크 모드로 전환',
      enterWorkspaceUser: (h) => `워크스페이스 열기 (@${h})`,
      openWebApp: '웹 버전 열기 →',
    },
    hero: {
      eyebrow: '다이어리형 투두리스트 · 오프라인 우선 & 클라우드 동기화 · 스트레스 없는 습관 기록',
      titleMain: '작은 실천마다 따뜻한 울림이 남습니다.',
      titleSub: '복잡한 하루를 차분하고 든든한 한 페이지의 다이어리로.',
      desc: '하나씩 적고, 차근차근 완성하세요. 지브리 감성의 따뜻한 해변 일러스트 속에서 일정 관리, 손그림 뽀모도로 집중, 친구들과의 스터디·습관 인증까지 — 연속 기록 초기화 스트레스나 화면 감시 없이 온전히 나만의 속도를 지킵니다.',
      dlPreparing: '다운로드 준비 중…',
      dlWinTitle: 'Windows 클라이언트 다운로드',
      dlWinSub: (v) => `${v} · 설치 버전 Setup.exe (우측 상단 항상 위 스티커 메모 포함)`,
      openWebTitle: '✨ 설치 없이 웹 버전 바로 열기',
      openWebSub: '회원가입 없이 즉시 사용 · 로컬 저장 & 클라우드 동기화 지원',
      dlPortable: '📦 Windows 무설치 포터블 버전 (.zip) 다운로드',
      otherPlatforms: 'macOS / iOS 지원 현황 보기 ↓',
      setupPendingNotice:
        'Windows 설치 파일(Setup.exe)을 패키징 중입니다. 무설치 포터블(.zip)을 받거나 설치 없는 웹 버전을 지금 바로 이용해 보세요.',
      portablePendingNotice:
        '무설치 포터블(.zip) 패키지를 업로드 중입니다. 먼저 설치 없이 웹 버전에서 모든 기능을 바로 사용할 수 있습니다.',
      networkFallbackNotice: '다운로드 서버에 일시적으로 연결할 수 없습니다. 설치 없는 웹 버전을 바로 이용해 보세요.',
      tryWebNow: '웹 버전 바로 체험하기 →',
    },
    demo: {
      stageAria: '제품 인터랙티브 미리보기',
      todayTitle: '오늘',
      todayDateMeta: '12월 29일 (화) · 해변 다이어리',
      echoChip: '✦ 어제의 울림: 가장 중요한 작은 일 하나부터 시작하기',
      habitTag: '오늘의 습관',
      habitTitle: '아침 독서 20분',
      habitDone: '인증 완료!',
      habitTry: '클릭해 보세요',
      listHead: '오늘 할 일 (클릭해서 체크 체험)',
      listProgress: (d, t) => `${d} / ${t} 완료`,
      importantBadge: '★ 중요',
      tasks: [
        { title: '이번 주 프로젝트 업데이트 노트 정리', tag: '서비스 출시' },
        { title: '오후 3시 전 바탕화면 스티커 메모 디테일 점검', tag: '서비스 출시' },
        { title: '저녁 20분 산책하고 꽃 한 다발 사 오기', tag: '일상' },
      ],
      miniFocus: '⏱ 21:45 · 집중 타이머 진행 중 ⏸',
      miniInput: '＋ 할 일을 적고 Enter로 오늘에 추가',
      miniCaption: 'Windows 전용 · 우측 상단 항상 위 반투명 스티커 메모',
    },
    features: {
      kicker: 'CORE EXPERIENCE',
      heading: '단순한 체크리스트를 넘어, 마음의 여유를 지켜주는 데일리 다이어리',
      subheading: '기록 → 배정 → 집중 → 완료 → 회고로 이어지는 모든 흐름을 손끝에 맞도록 다듬었습니다.',
      desktopBadge: 'Windows 데스크톱 전용',
      cards: [
        {
          tag: '01 · 빠른 기록과 일정 정리',
          title: '자연어 단축 입력, 아이젠하워 4사분면 & 밀린 할 일 원클릭 순연',
          descPrefix: '입력창에 ',
          codeSample: '내일 주간 회의 자료 준비 !',
          descSuffix:
            ' 처럼 적으면 날짜와 중요 별표를 자동 인식합니다. 리스트·중요/긴급 4사분면 드래그·월간 캘린더를 자유롭게 오가고, 미처 못 끝낸 지난 할 일도 버튼 한 번으로 부담 없이 오늘로 옮길 수 있습니다.',
          alt: '빠른 할 일 입력과 4사분면 일정 관리 일러스트',
        },
        {
          tag: '02 · 데스크톱 생산성 핵심',
          title: '우측 상단 항상 위 반투명 스티커 메모 + 전역 단축키',
          descPrefix:
            '코딩, 문서 작업, 화상 회의 중에도 클릭 한 번으로 메인 창을 화면 우측 상단의 반투명 스티커 메모로 접어 두세요. 3단계 투명도 조절, 8방향 크기 조절, ',
          codeSample: 'Alt + Shift + E',
          descSuffix: ' 전역 단축키 즉시 메모, 시스템 트레이 상주를 지원합니다.',
          alt: '윈도우 우측 상단 항상 위 반투명 스티커 메모',
        },
        {
          tag: '03 · 프로젝트 · 습관 · 소대(팀)',
          title: '가벼운 개인 프로젝트 관리부터 6자리 초대코드 스터디 그룹까지',
          desc: '같은 할 일 목록을 체크리스트, 3열 칸반 보드, 단계별 로드맵으로 전환해 보세요. 공개 습관 홀에서 함께 인증하거나, 6자리 초대코드로 친구·스터디원과 소대를 만들어 공동 프로젝트와 완료 보상을 함께 달성할 수 있습니다.',
          alt: '칸반 프로젝트 관리와 스터디 소대 협업',
        },
        {
          tag: '04 · 집중과 어제의 울림',
          title: '손그림 뽀모도로 타이머와 다음 날 아침을 여는 한 줄 회고',
          desc: '카운트다운·스톱워치·부드러운 여가 시간 예산을 함께 제공합니다. 잠들기 전 편지지에 남긴 한 문장이 다음 날 아침 오늘 페이지 상단에 「어제의 울림」으로 조용히 떠오릅니다.',
          alt: '손그림 뽀모도로 타이머와 하루 한 줄 회고',
        },
      ],
    },
    promises: {
      kicker: 'OUR PROMISE',
      heading: '번아웃을 막는 세 가지 다정한 원칙',
      subheading: '좋은 생산성 도구는 불안을 부추기지 않고 마음을 가볍게 해 주어야 합니다.',
      items: [
        {
          pill: '🌱 중단해도 벌칙 없음',
          title: '연속 기록 초기화 없음, 빨간 경고 없음',
          desc: '바쁜 날 하루 쉬어가도 그동안 쌓은 습관 횟수가 0으로 리셋되지 않습니다. 죄책감 없이 언제든 다시 이어갈 수 있도록 진짜 걸음만 기록합니다.',
        },
        {
          pill: '🔒 프라이버시 & 오프라인 우선',
          title: '화면 감시 제로, 자유로운 JSON 백업',
          desc: '실행 중인 프로그램이나 화면을 절대 감시하거나 차단하지 않습니다. 로그인 없이 로컬에서 바로 쓸 수 있고 언제든 JSON 파일로 내보내고 복원할 수 있습니다.',
        },
        {
          pill: '🍃 딱딱한 업무 툴 느낌 배제',
          title: '종이 다이어리의 따뜻한 질감과 여백',
          desc: '복잡한 성과 대시보드 대신, 따뜻한 종이 질감과 낮·밤으로 바뀌는 수채화 풍경 속에서 차분하게 할 일에 집중하세요.',
        },
      ],
    },
    articlesPreview: {
      kicker: 'ECHO JOURNAL',
      heading: '다이어리 칼럼 · 지치지 않는 생산성과 습관 가이드',
      viewAll: (n) => `전체 칼럼 ${n}편 모두 보기 →`,
      readingMins: (m) => `${m}분 분량`,
      readArticle: '칼럼 읽기 →',
    },
    downloads: {
      kicker: 'GET ECHOTODO',
      heading: '가장 편한 방법으로 EchoTodo 다이어리를 시작하세요',
      subheading: '같은 클라우드 계정으로 로그인하면 Windows 데스크톱과 웹 버전의 할 일·습관·소대가 실시간 동기화됩니다.',
      win: {
        title: 'Windows 데스크톱',
        badge: (v) => `추천 · ${v}`,
        osNote: 'Windows 10 / 11 (64비트) 지원',
        perks: [
          '✓ 전용 우측 상단 항상 위 반투명 스티커 메모 (3단계 투명도 · 자유 크기 조절)',
          '✓ Alt + Shift + E 전역 단축키로 어떤 창에서든 즉시 기록',
          '✓ 시스템 트레이 상주, 빠른 로컬 저장 + 실시간 클라우드 동기화',
        ],
        setupBtn: '⬇ 설치 프로그램 다운로드 (Setup.exe)',
        setupSub: (size) => `바탕화면 바로가기 및 제거 프로그램 자동 생성 · ${size}`,
        setupDefaultSize: '일상 사용 추천',
        portableBtn: '📦 무설치 포터블 다운로드 (.zip)',
        portableSub: (size) => `압축만 풀면 바로 실행 · ${size}`,
        portableDefaultSize: '휴대용 폴더에 적합',
        trustNote: '광고·번들 프로그램·백그라운드 감시 없음. 설치가 필요 없는 포터블(.zip) 버전도 함께 제공됩니다.',
      },
      web: {
        title: 'Web 브라우저 버전',
        badge: '즉시 실행',
        osNote: 'PC 및 모바일 최신 브라우저 모두 지원',
        perks: [
          '✓ 설치·회원가입 없이 브라우저만 열면 모든 기능 즉시 사용',
          '✓ 모바일 반응형 지원으로 이동 중에도 체크 및 습관 인증 가능',
          '✓ 비로그인 시 현재 브라우저에 안전 저장, 로그인 시 데스크톱과 동기화',
        ],
        btn: '✨ 지금 웹 버전 열기 →',
        sub: '한국어 · English · 简体中文 · 日本語 지원',
      },
      mac: {
        title: 'macOS 데스크톱',
        badge: '출시 예정',
        osNote: 'Apple Silicon & Intel',
        desc: '메뉴 막대 상주와 플로팅 스티커 메모를 담은 macOS 네이티브 버전을 준비 중입니다. 지금은 Mac 브라우저에서 웹 버전을 바로 이용하실 수 있습니다.',
      },
      ios: {
        title: 'iOS 모바일 앱',
        badge: '출시 예정',
        osNote: 'iPhone & iPad · 순정 SwiftUI',
        desc: '언제 어디서나 오늘 할 일과 원탭 습관 인증, 기념 카드를 확인할 수 있는 SwiftUI 네이티브 앱을 준비하고 있습니다.',
      },
    },
    footer: {
      brandTitle: 'EchoTodo',
      motto: '· 작은 실천마다 따뜻한 울림이 남습니다.',
      workspace: '웹 워크스페이스',
      articles: '다이어리 칼럼',
      features: '주요 기능',
      downloads: '다운로드',
      privacy: '개인정보 처리방침',
      lightTheme: '라이트 테마',
      darkTheme: '다크 테마',
    },
    editorial: {
      badge: '칼럼',
      homeLink: '홈',
      articlesLink: '전체 칼럼',
      downloadsLink: '다운로드',
      openWebBtn: '웹 버전 열기 →',
      kicker: 'ECHO JOURNAL · 다정한 생산성과 다이어리 가이드',
      heading: 'EchoTodo 다이어리 칼럼',
      lead: '불안을 만들지 않는 일상 정리법: 윈도우 우측 상단 반투명 스티커 메모, 초기화 없는 습관 기록, 4사분면 & 칸반 프로젝트 관리, 잠들기 전 30초 회고 노하우를 나눕니다.',
      allCategory: '전체',
      categories: ['데스크톱 활용', '다이어리 정리법', '프로젝트 & 스터디', '집중과 회고'],
      searchPlaceholder: '칼럼 또는 키워드 검색 (예: 스티커 메모, 4사분면, 뽀모도로, 스터디)…',
      searchAria: '칼럼 검색',
      countLabel: (n) => `총 ${n}편의 오리지널 가이드`,
      readingTime: (m) => `약 ${m}분 소요`,
      publishedOn: (d) => `${d} 발행`,
      readFull: '전문 읽기 →',
      takeawaysTitle: '✦ 핵심 요약',
      tocTitle: '목차',
      sidePromoSub: '하나씩 적고, 차근차근 완성하기',
      sidePromoDesc: '부담 없는 다이어리형 투두 & 습관 앱. 윈도우 우측 상단 스티커 메모와 클라우드 동기화 지원.',
      sideDlWin: 'Windows 버전 받기',
      sideOpenWeb: '설치 없이 웹 버전 열기 →',
      ctaHeading: '나만의 편안한 EchoTodo 다이어리를 시작해 볼까요?',
      ctaDesc: 'Windows 데스크톱(항상 위 스티커 메모 포함)과 무설치 웹 버전을 무료로 이용할 수 있습니다.',
      ctaDlWin: '⬇ Windows 버전 다운로드',
      ctaOpenWeb: '✨ 웹 버전 바로 열기',
      relatedHeading: '이어서 읽기',
      viewAllArticles: '전체 칼럼 보기 →',
      notFoundTitle: '해당 글을 찾을 수 없습니다',
      notFoundDesc: '링크가 변경되었을 수 있습니다. 칼럼 목록에서 모든 생산성 가이드를 확인해 보세요.',
      backToHub: '전체 칼럼 보러 가기 →',
    },
    privacy: {
      kicker: 'PRIVACY & DATA OWNERSHIP',
      heading: '개인정보 보호 및 데이터 소유권 안내',
      updatedAt: '최종 업데이트: 2026-12-29',
      lead: 'EchoTodo는 개인과 소규모 팀의 평온한 집중을 위해 만들어졌습니다. 화면 감시나 광고 추적기를 절대 사용하지 않으며, 작성한 모든 기록의 소유권은 오직 사용자에게 있습니다.',
      sections: [
        {
          title: '1. 회원가입 없는 오프라인 우선 (Local-First)',
          paragraphs: [
            '로그인하지 않고 사용할 때 모든 프로젝트, 할 일, 습관 체크인, 뽀모도로 기록 및 회고 메모는 현재 기기의 브라우저(IndexedDB / LocalStorage) 또는 PC 로컬 폴더에만 저장되며 외부 서버로 전송되지 않습니다.',
          ],
        },
        {
          title: '2. 선택적 클라우드 동기화 및 최소한의 계정 정보',
          paragraphs: [
            '여러 기기 동기화와 소대(팀) 협업을 위해 가입할 때도 휴대폰 번호나 실명 인증 없이 아이디와 단방향 암호화(bcrypt)된 비밀번호만 사용합니다.',
          ],
        },
        {
          title: '3. 화면·프로세스·브라우저 기록 감시 제로',
          paragraphs: [
            '일일 여가 시간 예산 기능이나 Windows 데스크톱 앱을 사용하더라도 사용자가 직접 시작한 타이머 시간만 계산하며, 실행 중인 다른 프로그램·브라우저 기록·클립보드·화면을 절대 읽거나 차단하지 않습니다.',
          ],
        },
        {
          title: '4. 자유로운 JSON 백업 내보내기 및 복원',
          paragraphs: [
            '설정 메뉴에서 언제든 전체 워크스페이스를 표준 JSON 파일로 내보내거나 다시 가져올 수 있으며, 가져오기 전 기존 데이터도 자동으로 안전하게 백업됩니다.',
          ],
        },
      ],
    },
    seo: {
      home: {
        title: 'EchoTodo - 다이어리 투두리스트, 윈도우 항상 위 스티커 메모, 뽀모도로 & 습관 트래커',
        description:
          'EchoTodo(에코투두): 하나씩 적고, 차근차근 완성하기. 윈도우 바탕화면 우측 상단 반투명 스티커 메모, 아이젠하워 4사분면, 손그림 뽀모도로 타이머, 스트레스 없는 습관 인증과 스터디 소대 협업 앱.',
        keywords: [
          'EchoTodo',
          '에코투두',
          '투두리스트 프로그램',
          '윈도우 바탕화면 스티커 메모',
          '항상 위 메모장 할일',
          '뽀모도로 타이머',
          '습관 트래커',
          '스터디 플래너 앱',
        ],
      },
      articles: {
        title: 'EchoTodo 다이어리 칼럼 - 윈도우 스티커 메모 투두, 습관 관리 & 뽀모도로 가이드',
        description:
          '윈도우 우측 상단 반투명 스티커 메모 활용법, 연속 기록 부담 없는 습관 만들기, 4사분면 & 칸반 일정 정리, 잠들기 전 30초 회고 가이드를 소개합니다.',
        keywords: ['윈도우 스티커 메모 투두', '투두리스트 추천', '아이젠하워 매트릭스', '뽀모도로 공부법'],
      },
      privacy: {
        title: '개인정보 보호 및 데이터 안내 | EchoTodo',
        description: 'EchoTodo 개인정보 정책: 가입 없는 오프라인 사용, 화면 감시 제로, 광고 추적 없음, 자유로운 JSON 백업 내보내기.',
        keywords: ['EchoTodo 개인정보', '오프라인 투두리스트', '안전한 할일 앱'],
      },
    },
  },
};
