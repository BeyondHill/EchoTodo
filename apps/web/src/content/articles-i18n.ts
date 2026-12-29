import { SEO_ARTICLES } from './articles.ts';
import type { SeoArticle } from './articles.ts';
import type { AppLocale } from '../i18n/core.ts';

export interface LocalizedSeoArticle {
  slug: string;
  title: string;
  seoTitle: string;
  summary: string;
  category: string;
  publishedAt: string;
  updatedAt: string;
  readingMinutes: number;
  keywords: string[];
  sceneKey: SeoArticle['sceneKey'];
  takeaways: string[];
  sections: SeoArticle['sections'];
}

const EN_ARTICLES: LocalizedSeoArticle[] = [
  {
    slug: 'windows-floating-sticky-note-todo',
    title: 'How to Choose a Windows Always-on-Top Sticky Note Todo That Never Blocks Your Work',
    seoTitle: 'Best Windows Always-on-Top Translucent Sticky Note Todo Workflow | EchoTodo',
    summary:
      'Full-screen task managers hide behind browser tabs, while classic sticky notes lack checklists and timers. Here is how a top-right translucent sticky note keeps today’s priorities effortlessly in sight.',
    category: 'Desktop Workflow',
    publishedAt: '2026-12-26',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      'Windows always on top sticky note',
      'translucent desktop todo widget',
      'top right sticky note Windows 11',
      'global hotkey quick capture todo',
    ],
    sceneKey: 'coast',
    takeaways: [
      'Pinning a compact list to the top-right 15% of your monitor avoids overlapping code editors, documents, and video calls.',
      'Three opacity steps (100% / 88% / 75%) let your checklist blend gently into wallpapers without stealing focus.',
      'Global shortcut Alt + Shift + E captures sudden thoughts in 2 seconds without breaking deep work.',
    ],
    sections: [
      {
        id: 'why-hidden-lists-fail',
        heading: '1. Why Full-Screen Todo Apps Go Forgotten by 10:30 AM',
        paragraphs: [
          'Most people diligently plan their morning inside a full-screen productivity app — and promptly bury that window beneath twenty browser tabs, an IDE, and Slack.',
          'Out of sight quickly becomes out of mind. Conversely, bulky desktop widgets clutter your screen and feel suffocating. The sweet spot is a compact, always-on-top sticky note tucked neatly into the top-right corner.',
        ],
      },
      {
        id: 'translucent-top-right-design',
        heading: '2. Three Details That Make a Desktop Sticky Note Truly Livable',
        paragraphs: [
          'In EchoTodo for Windows, clicking the mini-note icon smoothly glides the main journal into a crisp top-right card designed around daily ergonomics:',
        ],
        bullets: [
          '3-Step Translucent Glass (100% / 88% / 75%): Keep tasks readable while letting underlying windows breathe.',
          '8-Edge Free Resizing: Shrink it to a 3-line focus card during meetings, or stretch it taller when reviewing afternoon steps.',
          'Live Pomodoro Pill Inside the Note: Pause or check remaining focus minutes without ever reopening the full window.',
        ],
        quote: 'A great desktop note never shouts at you — it quietly waits in the corner whenever your eyes glance up.',
      },
      {
        id: 'hotkey-to-review-loop',
        heading: '3. Pairing Alt + Shift + E with One-Line Quick Capture',
        paragraphs: [
          'Whenever an errand pops into your head mid-coding, press Alt + Shift + E, type a line (add "!" at the end for priority), hit Enter, and keep working. Your flow stays unbroken, and nothing slips through the cracks.',
        ],
      },
    ],
  },
  {
    slug: 'non-punitive-todo-and-habit-tracker',
    title: 'Why Streak Counters Cause Burnout — And How a Non-Punitive Habit & Todo Journal Works',
    seoTitle: 'Non-Punitive Habit Tracker & Todo App Without Streak Anxiety | EchoTodo',
    summary:
      'Broken streaks and angry red overdue badges make people abandon their planners altogether. Discover how cumulative check-ins and 1-click gentle rescheduling build lasting consistency.',
    category: 'Journal Methods',
    publishedAt: '2026-12-27',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      'non-punitive habit tracker',
      'habit tracker without streak anxiety',
      'ADHD friendly todo app',
      'cozy productivity app',
    ],
    sceneKey: 'habits',
    takeaways: [
      'All-or-nothing streak counters turn a single sick day or busy weekend into total quitting ("what-the-hell effect").',
      'Counting total days lit up — instead of consecutive perfection — rewards showing up again after any pause.',
      'One-click overdue rollover clears yesterday’s backlog in two seconds without guilt.',
    ],
    sections: [
      {
        id: 'streak-trap',
        heading: '1. The Hidden Fragility of "47-Day Streaks"',
        paragraphs: [
          'Gamified productivity apps love punishing missed days: lose hearts, watch a virtual pet wither, or reset a 40-day streak back to zero.',
          'Behavioral psychology calls the fallout the "what-the-hell effect." Once a streak breaks, users feel defeated and stop opening the app entirely.',
        ],
      },
      {
        id: 'cumulative-echoes',
        heading: '2. Cumulative Footprints Over Fragile Chains',
        paragraphs: [
          'EchoTodo follows a strict non-punitive philosophy. Every habit check-in permanently adds to your monthly and lifetime count. Pause a habit during travel or finals week, and resume whenever you are ready.',
        ],
        bullets: [
          'Gentle Overdue Rollover: Unfinished tasks sit calmly in a collapsible group with a 1-click "Move to Today" or "Return to Inbox" action.',
          'Self-Chosen Wish Rewards: Tie 20 reading check-ins or a finished project to a real-life treat — like a favorite café pastry or a movie night.',
        ],
      },
    ],
  },
  {
    slug: 'quadrant-kanban-lunar-calendar-planning',
    title: 'From Quick Capture to Eisenhower Matrix & Kanban: Lightweight Project Planning for Solo Makers & Small Squads',
    seoTitle: 'Eisenhower Matrix, 3-Column Kanban & 6-Digit Squad Todo Guide | EchoTodo',
    summary:
      'You do not need heavyweight enterprise ticket software to ship side projects or study with friends. Switch the exact same tasks between checklist, 4-quadrant matrix, Kanban, and roadmap.',
    category: 'Projects & Squads',
    publishedAt: '2026-12-28',
    updatedAt: '2026-12-29',
    readingMinutes: 6,
    keywords: [
      'Eisenhower matrix todo app',
      'lightweight Kanban project manager',
      'study buddy habit group app',
      'solo developer todo tool',
    ],
    sceneKey: 'projects',
    takeaways: [
      'One task database, four lenses: Checklist for execution, Eisenhower Matrix for triage, Kanban for flow, and Roadmap for milestones.',
      'Protect Quadrant II (Important, Not Urgent) before urgent trivia swallows your week.',
      'Share a 6-character invite code to co-check habits and claim shared tasks with 2–12 teammates or study partners.',
    ],
    sections: [
      {
        id: 'four-views-one-list',
        heading: '1. Four Views on the Same Tasks — Zero Duplicate Typing',
        paragraphs: [
          'In EchoTodo, tasks are never trapped inside a single layout. Start by dumping ideas into your Inbox, drag them across the Urgent × Important 4-Quadrant Matrix on Monday morning, and track multi-week deliverables across a clean 3-column Kanban board (To Do · In Progress · Done).',
        ],
      },
      {
        id: 'six-digit-squads',
        heading: '2. Cozy Collaboration with 6-Digit Invite Codes',
        paragraphs: [
          'Setting up a workspace for a couple, thesis group, or indie duo should take ten seconds, not an enterprise onboarding wizard. Generate a 6-character squad code to co-track daily habits, assign lightweight project tasks, and celebrate shared milestones together.',
        ],
      },
    ],
  },
  {
    slug: 'pomodoro-entertainment-budget-daily-review',
    title: "Pomodoro + A 30-Second Nightly Note: How 'Yesterday’s Echo' Anchors Your Next Morning",
    seoTitle: 'Pomodoro Timer, Gentle Leisure Budget & 30-Second Daily Review | EchoTodo',
    summary:
      'Combine a hand-drawn Pomodoro timer (15/25/45/60m & count-up stopwatch) with a single sentence written before sleep — and wake up to clear, calm direction.',
    category: 'Focus & Review',
    publishedAt: '2026-12-29',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      'Pomodoro timer with daily review',
      '15 minute micro Pomodoro procrastination',
      'daily reflection journal app',
      'mindful leisure time budget',
    ],
    sceneKey: 'focus',
    takeaways: [
      'Overcome procrastination with a 15-minute micro-Pomodoro or open-ended count-up timer.',
      'Budget guilt-free daily leisure minutes with gentle reminders instead of invasive app blockers.',
      'One sentence written at night becomes the "Yesterday’s Echo" pill on tomorrow’s Today banner.',
    ],
    sections: [
      {
        id: 'micro-pomodoro-start',
        heading: '1. Starting Without Friction: 15-Min Presets & Stopwatch Mode',
        paragraphs: [
          'Dreading a big task? Pick the 15-minute preset or switch to Count-Up mode. When a focus round finishes, EchoTodo offers a 1-click card to check off your linked task or brew tea for a 5-minute rest.',
        ],
      },
      {
        id: 'yesterdays-echo',
        heading: "2. The 30-Second Nightly Note That Greets You Tomorrow",
        paragraphs: [
          'Long journaling templates feel like homework. Instead, EchoTodo gives you a single lined stationery card in Daily Review: write one takeaway or your very first small step for tomorrow. The next morning, that line sits quietly on your Today coastal header — a warm bridge from yesterday’s self.',
        ],
      },
    ],
  },
];

const JA_ARTICLES: LocalizedSeoArticle[] = [
  {
    slug: 'windows-floating-sticky-note-todo',
    title: 'Windowsデスクトップ右上に常駐する半透明「付箋ToDo」活用術——邪魔にならず忘れないタスク管理',
    seoTitle: 'Windows 常に手前に表示できる半透明デスクトップ付箋ToDo活用法 | EchoTodo',
    summary:
      '全画面のToDoアプリは裏に隠れて忘れがち、従来の付箋アプリはチェックやタイマーが物足りない。画面右上15%に半透明で常駐する「手帳ふせん」がデスクワークを変える理由を解説します。',
    category: 'デスクトップ仕事術',
    publishedAt: '2026-12-26',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      'Windows デスクトップ 付箋 ToDo',
      '常に手前に表示 タスク管理',
      '半透明 付箋 アプリ Windows11',
      'グローバルショートカット メモ',
    ],
    sceneKey: 'coast',
    takeaways: [
      '画面の右上コーナーはエディタやブラウザの本文と重なりにくく、視線を少し上げるだけで今日の予定を確認できます。',
      '3段階の透明度（100% / 88% / 75%）と自由リサイズにより、壁紙や作業ウィンドウに自然に溶け込みます。',
      'Alt + Shift + E でどのアプリを開いていても2秒でメモを追加でき、集中を途切れさせません。',
    ],
    sections: [
      {
        id: 'why-hidden-lists-fail',
        heading: '1. なぜ朝に立てたToDoリストは昼前に忘れられるのか？',
        paragraphs: [
          '朝一番にタスク管理アプリで完璧な予定を立てても、いざ仕事が始まるとブラウザのタブやエディタ、チャットツールの裏に隠れてしまい、夕方まで一度も開かなかった経験はないでしょうか。',
          '「目に入らない予定は存在しないのと同じ」になってしまいます。一方で大きなウィンドウを常に開いておくのは画面が狭くなりストレスになります。そこで活躍するのが、画面右上にコンパクトに常駐する半透明の付箋モードです。',
        ],
      },
      {
        id: 'translucent-top-right-design',
        heading: '2. 毎日使いたくなる「右上・半透明ふせん」3つの工夫',
        paragraphs: [
          'EchoTodo の Windows デスクトップ版では、タイトルバーのボタンひとつでメイン画面が右上の小さな手帳付箋へと滑らかに切り替わります。',
        ],
        bullets: [
          '3段階の透過表示（100% / 88% / 75%）：背後の資料を邪魔せず、文字はくっきり読みやすい絶妙なバランス。',
          '8方向の自由なサイズ変更：会議中は3行だけの最小サイズに、作業整理中は縦に広げて一覧表示に。',
          'ポモドーロ残り時間も付箋内に表示：メイン画面に戻らなくても一時停止や完了チェックが完結します。',
        ],
        quote: '良いデスクトップ付箋は主張しすぎず、ふと顔を上げたときに次の小さな一歩を教えてくれます。',
      },
      {
        id: 'hotkey-to-review-loop',
        heading: '3. Alt + Shift + E と自然言語ショートカットで「忘れる前に書く」',
        paragraphs: [
          '作業中にふと思い出した用事は、Alt + Shift + E を押して「明日 請求書を送る !」と入力して Enter を押すだけ。日程と重要マークが自動でセットされ、すぐに元の作業へ戻れます。',
        ],
      },
    ],
  },
  {
    slug: 'non-punitive-todo-and-habit-tracker',
    title: '連続記録が途切れてもリセットされない習慣トラッカー｜自分を責めない手帳式タスク管理',
    seoTitle: '挫折しない習慣トラッカー＆自分を責めない手帳式ToDoアプリ | EchoTodo',
    summary:
      '「1日忘れただけで連続記録がゼロになる」「期限切れの赤い警告を見るのがつらい」——そんな効率アプリ疲れを解消する、累積カウントとワンクリック順延の考え方。',
    category: '手帳メソッド',
    publishedAt: '2026-12-27',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      '習慣トラッカー 挫折しない',
      '手帳式 タスク管理 アプリ',
      'ToDoリスト 続かない',
      '優しい 習慣化 アプリ',
    ],
    sceneKey: 'habits',
    takeaways: [
      '厳しすぎる「連続日数（ストリーク）」は、1日休んだ瞬間にやる気を奪う原因になります。',
      '途切れてもゼロに戻さず「累計で灯した日数」を積み上げる仕組みなら、いつでも気持ちよく再開できます。',
      'やり残した予定も赤い警告ではなく、ワンクリックで穏やかに今日や未定ボックスへ移せます。',
    ],
    sections: [
      {
        id: 'streak-trap',
        heading: '1. 「連続30日」が途切れた瞬間にアプリを開かなくなる理由',
        paragraphs: [
          '体調を崩した日や残業で疲れた夜、たった1日チェックを忘れただけで積み上げた数字が「0」に戻ってしまうと、「もうどうでもいいや」と習慣ごと手放してしまいがちです。',
        ],
      },
      {
        id: 'cumulative-echoes',
        heading: '2. 罰するのではなく、灯した足跡だけを静かに残す',
        paragraphs: [
          'EchoTodo は「延期しても減点しない・離れても急かさない」を原則にしています。習慣チェックは今月・累計の達成回数としてそのまま残り、お休み期間中は「一時休止」にしておくこともできます。',
        ],
        bullets: [
          'ワンクリック順延：前日までの未完了タスクは折りたたんで落ち着いて表示され、ボタンひとつで今日に引き継げます。',
          '自分へのご褒美ウィッシュリスト：「読書20回でお気に入りのカフェへ行く」など、小さな楽しみを目標に添えられます。',
        ],
      },
    ],
  },
  {
    slug: 'quadrant-kanban-lunar-calendar-planning',
    title: 'メモ感覚の素早い記録から4象限マトリクス・カンバンへ：個人と少人数チームの軽やかなプロジェクト管理',
    seoTitle: 'アイゼンハワー4象限マトリクス・カンバン・少人数チーム共有ToDo活用術 | EchoTodo',
    summary:
      '大げさな業務管理ツールは不要。同じタスクリストを「チェックリスト・重要×緊急の4象限・3列カンバン・ロードマップ」にワンクリックで切り替え、6桁コードで仲間とも共有できます。',
    category: 'プロジェクト＆仲間',
    publishedAt: '2026-12-28',
    updatedAt: '2026-12-29',
    readingMinutes: 6,
    keywords: [
      'アイゼンハワーマトリクス アプリ',
      '個人 プロジェクト管理 カンバン',
      '勉強仲間 習慣共有 アプリ',
      '軽量 タスク管理 ツール',
    ],
    sceneKey: 'projects',
    takeaways: [
      '二重入力なしで、同じタスクをリスト・4象限・カンバン・フェーズ別ロードマップの4視点で切り替え可能。',
      '「緊急ではないが重要な第2象限」をドラッグ操作で視覚的に守れます。',
      '6桁の招待コードを送るだけで、友人やパートナー、勉強仲間と気軽に習慣やプロジェクトを共有できます。',
    ],
    sections: [
      {
        id: 'four-views-one-list',
        heading: '1. タスクを書き直さず「見方」だけを切り替える心地よさ',
        paragraphs: [
          '思いついたときは未整理ボックスへサッとメモし、週の始まりには「重要×緊急」の4象限ボードで優先順位を整理。複数週にわたる制作や資格勉強は3列カンバン（未着手・進行中・完了）で進捗を眺めることができます。',
        ],
      },
      {
        id: 'six-digit-squads',
        heading: '2. 6桁の招待コードで始める、プレッシャーのない「小隊」共創',
        paragraphs: [
          '2〜12人の友人や勉強仲間と6桁コードを共有するだけで、毎日の習慣を一緒に点灯したり、共同プロジェクトのタスクを分担したり、目標達成のご褒美を一緒に目指すことができます。',
        ],
      },
    ],
  },
  {
    slug: 'pomodoro-entertainment-budget-daily-review',
    title: '手描きポモドーロタイマーと寝る前30秒の「1行振り返り」が翌朝の道しるべになる理由',
    seoTitle: 'ポモドーロタイマー（15分開始）と寝る前30秒の1行振り返り手帳術 | EchoTodo',
    summary:
      '先延ばしを防ぐ15分マイクロ・ポモドーロ＆カウントアップ計測と、夜に便箋へ書くたった1行のメモ。翌朝「昨日の響き」として今日の画面に届く穏やかなサイクルを紹介します。',
    category: '集中と振り返り',
    publishedAt: '2026-12-29',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      'ポモドーロタイマー アプリ PC',
      '先延ばし 対策 15分',
      '1行日記 振り返り アプリ',
      'デジタル手帳 習慣',
    ],
    sceneKey: 'focus',
    takeaways: [
      '気分が乗らない日は「15分だけ」のショートプリセットやストップウォッチ形式で着手のハードルを下げられます。',
      '娯楽時間予算はアプリを強制遮断せず、自分で納得して切り上げるための優しい目安として機能します。',
      '夜に書いた1行メモが翌朝の「昨日の響き」となり、迷わず1日の最初のタスクに入れます。',
    ],
    sections: [
      {
        id: 'micro-pomodoro-start',
        heading: '1. 着手の重さを消す「15分プリセット」と完了後のワンタップ連携',
        paragraphs: [
          'EchoTodo の手描き風ポモドーロタイマーは 15 / 25 / 45 / 60 分のワンタップ切り替えとカウントアップに対応。1ラウンド終えると関連付けたタスクをその場で完了チェックしたり、お茶を淹れる5分休憩へスムーズに移れます。',
        ],
      },
      {
        id: 'yesterdays-echo',
        heading: '2. 長い日記はいらない——翌朝の自分に届ける「昨日の響き」',
        paragraphs: [
          '毎日の振り返りページにある罫線入りの便箋に、「明日は企画書のタイトルだけ書く」と1行だけ残してみてください。翌朝、海辺のヘッダーに『✦ 昨日の響き』としてその言葉が浮かび、穏やかに背中を押してくれます。',
        ],
      },
    ],
  },
];

const KO_ARTICLES: LocalizedSeoArticle[] = [
  {
    slug: 'windows-floating-sticky-note-todo',
    title: '윈도우 바탕화면 우측 상단 "항상 위 반투명 스티커 메모" 투두리스트 활용 가이드',
    seoTitle: '윈도우 바탕화면 항상 위 반투명 스티커 메모 투두리스트 추천 | EchoTodo',
    summary:
      '전체 화면 할 일 앱은 창 뒤에 가려져 잊히고, 기본 스티커 메모는 체크리스트와 타이머가 아쉽습니다. 작업 화면을 가리지 않고 우측 상단에 조용히 머무는 반투명 다이어리 메모 워크플로를 소개합니다.',
    category: '데스크톱 활용',
    publishedAt: '2026-12-26',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      '윈도우 바탕화면 스티커 메모',
      '항상 위 투두리스트 프로그램',
      '반투명 메모장 윈도우11',
      '전역 단축키 빠른 메모',
    ],
    sceneKey: 'coast',
    takeaways: [
      '모니터 우측 상단 모서리는 코드 에디터, 문서, 화상 회의 화면을 거의 가리지 않으면서 시선만 살짝 올려 오늘 할 일을 확인할 수 있습니다.',
      '3단계 투명도(100% / 88% / 75%)와 8방향 자유 크기 조절로 바탕화면에 자연스럽게 어우러집니다.',
      'Alt + Shift + E 전역 단축키로 어떤 프로그램에서든 흐름을 끊지 않고 2초 만에 할 일을 기록합니다.',
    ],
    sections: [
      {
        id: 'why-hidden-lists-fail',
        heading: '1. 아침에 적어 둔 투두리스트가 오전 11시면 잊히는 이유',
        paragraphs: [
          '출근이나 공부 시작 전 완벽하게 할 일 목록을 정리해도, 브라우저 탭 스무 개와 메신저, 작업 창이 겹치면 퇴근할 때까지 투두 앱을 한 번도 다시 열지 못하곤 합니다.',
          '눈에 보이지 않는 계획은 실행으로 이어지기 어렵습니다. EchoTodo Windows 버전은 메인 창을 클릭 한 번으로 우측 상단 반투명 스티커 메모로 전환해, 시야를 방해하지 않으면서 오늘 집중할 일을 항상 곁에 둡니다.',
        ],
      },
      {
        id: 'translucent-top-right-design',
        heading: '2. 매일 켜 두어도 답답하지 않은 3가지 디테일',
        paragraphs: [
          '단순히 창을 작게 줄인 것이 아니라 데스크톱 멀티태스킹에 맞춘 전용 미니 뷰로 동작합니다.',
        ],
        bullets: [
          '3단계 반투명 모드(100% / 88% / 75%): 뒤쪽 문서를 비추면서도 글자는 또렷하게 읽힙니다.',
          '자유로운 모서리 크기 조절: 회의 중에는 3줄짜리 초소형 카드로, 오후 일정 점검 때는 길게 늘려 한눈에 확인하세요.',
          '뽀모도로 타이머 실시간 표시: 미니 메모 안에서 바로 남은 집중 시간을 보고 일시정지하거나 할 일을 완료 체크할 수 있습니다.',
        ],
        quote: '좋은 바탕화면 메모는 소란스럽게 알림을 울리지 않고, 고개를 들었을 때 다음 할 일을 조용히 알려줍니다.',
      },
      {
        id: 'hotkey-to-review-loop',
        heading: '3. Alt + Shift + E와 자연어 입력으로 놓치지 않는 아이디어 수집',
        paragraphs: [
          '갑자기 떠오른 할 일은 Alt + Shift + E를 눌러 "내일 발표 자료 검토 !"라고 적고 Enter만 누르세요. 날짜와 중요 별표가 자동 지정되어 작업 흐름이 끊기지 않습니다.',
        ],
      },
    ],
  },
  {
    slug: 'non-punitive-todo-and-habit-tracker',
    title: '하루 빼먹어도 초기화되지 않는 습관 트래커 & 투두리스트: 죄책감 없는 다이어리 시간 관리',
    seoTitle: '연속 기록 스트레스 없는 습관 트래커 & 다정한 투두리스트 | EchoTodo',
    summary:
      '하루 쉬었다고 30일 연속 기록이 0으로 리셋되거나 빨간색 지연 경고가 가득 쌓이면 앱 자체를 멀리하게 됩니다. 누적 발자국과 원클릭 순연으로 꾸준히 이어가는 방법을 알아봅니다.',
    category: '다이어리 정리법',
    publishedAt: '2026-12-27',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      '습관 트래커 앱 추천',
      '스트레스 없는 투두리스트',
      '다이어리형 일정 관리',
      '갓생 습관 기록',
    ],
    sceneKey: 'habits',
    takeaways: [
      '완벽주의를 강요하는 연속 스트릭(Streak)은 단 하루의 변수에도 쉽게 포기하게 만듭니다.',
      '초기화 대신 "이번 달과 누적 달성 일수"를 차곡차곡 쌓으면 언제든 가벼운 마음으로 다시 시작할 수 있습니다.',
      '밀린 할 일도 빨간 경고 대신 버튼 한 번으로 오늘 일정이나 대기함으로 부드럽게 옮길 수 있습니다.',
    ],
    sections: [
      {
        id: 'streak-trap',
        heading: '1. "연속 달성 0일"이 오히려 작심삼일을 부르는 이유',
        paragraphs: [
          '야근이나 시험 기간, 몸살로 하루 체크인을 놓쳤을 때 그동안 쌓은 숫자가 0으로 초기화되면 성취감 대신 피로감이 밀려옵니다. 도구가 사용자를 벌주기 시작하면 결국 앱을 열지 않게 됩니다.',
        ],
      },
      {
        id: 'cumulative-echoes',
        heading: '2. 벌칙 대신 진짜 걸음만 기록하는 누적 울림과 소원 보상',
        paragraphs: [
          'EchoTodo는 중단해도 깎지 않고, 미뤄도 다그치지 않습니다. 내가 불을 밝힌 모든 날이 그대로 남으며, "독서 20회 달성 시 좋아하는 디저트 먹기"처럼 나만의 소원 보상을 걸어 기분 좋은 동기를 만들 수 있습니다.',
        ],
      },
    ],
  },
  {
    slug: 'quadrant-kanban-lunar-calendar-planning',
    title: '빠른 메모부터 아이젠하워 4사분면·칸반 보드·6자리 초대코드 스터디 그룹까지 한 번에',
    seoTitle: '아이젠하워 4사분면, 칸반 보드 & 스터디 그룹 습관 인증 투두 가이드 | EchoTodo',
    summary:
      '복잡한 기업용 협업 툴 없이도 개인 프로젝트와 친구·연인·스터디원과의 공동 목표를 깔끔하게 관리하세요. 하나의 할 일 목록을 리스트, 4사분면, 칸반, 로드맵으로 즉시 전환할 수 있습니다.',
    category: '프로젝트 & 스터디',
    publishedAt: '2026-12-28',
    updatedAt: '2026-12-29',
    readingMinutes: 6,
    keywords: [
      '아이젠하워 매트릭스 투두',
      '개인 칸반 보드 프로그램',
      '스터디 그룹 습관 인증 앱',
      '가벼운 프로젝트 관리 툴',
    ],
    sceneKey: 'projects',
    takeaways: [
      '중복 입력 없이 동일한 할 일을 체크리스트, 중요×긴급 4사분면, 3열 칸반 보드, 단계별 로드맵으로 전환합니다.',
      '긴급한 잡무에 밀리기 쉬운 제2사분면(중요하지만 급하지 않은 목표)을 드래그 앤 드롭으로 지켜냅니다.',
      '6자리 초대코드 하나로 2~12명의 스터디원·친구와 함께 습관을 인증하고 공동 할 일을 나눌 수 있습니다.',
    ],
    sections: [
      {
        id: 'four-views-one-list',
        heading: '1. 할 일을 다시 적지 않고 관점만 바꾸는 4가지 뷰',
        paragraphs: [
          '떠오르는 생각은 대기함에 빠르게 적어 두고, 아침에는 아이젠하워 4사분면에서 우선순위를 정리하며, 자격증 준비나 사이드 프로젝트는 3열 칸반 보드(할 일 · 진행 중 · 완료)와 로드맵으로 한눈에 흐름을 파악해 보세요.',
        ],
      },
      {
        id: 'six-digit-squads',
        heading: '2. 눈치나 도배 없이 함께 성장하는 6자리 초대코드 소대(팀)',
        paragraphs: [
          '복잡한 초대 메일 대신 6자리 코드만 공유하면 스터디 메이트나 친구들과 즉시 소대를 꾸릴 수 있습니다. 서로의 습관 달성 불빛을 조용히 응원하고 공동 목표 보상을 함께 채워 보세요.',
        ],
      },
    ],
  },
  {
    slug: 'pomodoro-entertainment-budget-daily-review',
    title: '손그림 뽀모도로 타이머와 잠들기 전 30초 "하루 한 줄 회고"로 내일의 집중력 만들기',
    seoTitle: '15분 마이크로 뽀모도로 타이머 & 하루 한 줄 회고 다이어리 | EchoTodo',
    summary:
      '시작이 막막할 때 부담을 낮추는 15분 뽀모도로·스톱워치 모드와, 밤에 편지지에 남기는 단 한 문장의 회고가 다음 날 아침 「어제의 울림」으로 이어지는 루틴을 소개합니다.',
    category: '집중과 회고',
    publishedAt: '2026-12-29',
    updatedAt: '2026-12-29',
    readingMinutes: 5,
    keywords: [
      '뽀모도로 타이머 PC 웹',
      '미루는 습관 극복 15분',
      '하루 한 줄 회고 다이어리',
      '공부 집중 타이머',
    ],
    sceneKey: 'focus',
    takeaways: [
      '시작하기 싫은 일은 15분 프리셋이나 정방향 스톱워치로 진입 장벽을 낮춰 첫발을 뗄 수 있습니다.',
      '강제 차단 대신 스스로 인지하고 마무리하도록 돕는 부드러운 일일 여가 시간 예산을 제공합니다.',
      '잠들기 전 적은 한 문장이 다음 날 아침 오늘 배너의 「어제의 울림」으로 떠올라 하루의 첫 방향을 잡아줍니다.',
    ],
    sections: [
      {
        id: 'micro-pomodoro-start',
        heading: '1. 미루기를 멈추는 15분 프리셋과 집중 완료 후 원클릭 연동',
        paragraphs: [
          'EchoTodo의 손그림 뽀모도로는 15 / 25 / 45 / 60분 빠른 선택과 스톱워치 모드를 모두 지원합니다. 한 라운드가 끝나면 연결한 할 일을 그 자리에서 바로 완료 처리하거나 5분 티타임 휴식으로 자연스럽게 넘어갈 수 있습니다.',
        ],
      },
      {
        id: 'yesterdays-echo',
        heading: '2. 거창한 일기 대신 내일의 나에게 보내는 30초 한 줄 메모',
        paragraphs: [
          '매일 밤 일일 회고 페이지의 줄노트 카드에 오늘 느낀 점이나 내일 가장 먼저 할 작은 일 하나만 적어 보세요. 다음 날 아침 해변 배너 위에 「✦ 어제의 울림」으로 조용히 나타나 기분 좋은 출발을 도와줍니다.',
        ],
      },
    ],
  },
];

const LOCALIZED_ARTICLES: Record<AppLocale, LocalizedSeoArticle[]> = {
  'zh-CN': SEO_ARTICLES,
  en: EN_ARTICLES,
  ja: JA_ARTICLES,
  ko: KO_ARTICLES,
};

export function getArticlesForLocale(locale: AppLocale): LocalizedSeoArticle[] {
  return LOCALIZED_ARTICLES[locale] ?? SEO_ARTICLES;
}

export function findLocalizedArticle(locale: AppLocale, slug: string): LocalizedSeoArticle | undefined {
  const list = getArticlesForLocale(locale);
  return list.find((a) => a.slug === slug) ?? SEO_ARTICLES.find((a) => a.slug === slug);
}

/**
 * Checks whether a given article slug exists across all 4 locales (true for the 4 flagship guides),
 * enabling exact cross-locale `<link rel="alternate" hreflang="...">` tags and direct language switching!
 */
export function hasArticleInLocale(locale: AppLocale, slug: string): boolean {
  return (LOCALIZED_ARTICLES[locale] ?? []).some((a) => a.slug === slug);
}
