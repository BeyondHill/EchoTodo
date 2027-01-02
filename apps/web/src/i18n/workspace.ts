import { computed } from 'vue';
import type {
  Habit,
  HabitColor,
  HabitFrequency,
  HabitStatus,
  ProjectStatus,
  Reward,
  TaskCategory,
  TaskStatus,
  Workspace,
} from '../domain/model.ts';
import type { PublicHabitCategory } from '../domain/hall.ts';
import { HABIT_MILESTONE_THRESHOLDS } from '../domain/habits.ts';
import type { Frequency } from '../domain/planner.ts';
import { rewardProgress } from '../domain/rewards.ts';
import type { RewardProgress } from '../domain/rewards.ts';
import type { TaskQuadrant } from '../domain/views.ts';
import {
  formatClockHm,
  formatMonthDay,
  formatWeekdayLong,
  formatYearMonth,
  publicPathFor,
  shortWeekdaysFor,
} from './core.ts';
import type { AppLocale } from './core.ts';
import { useLocaleState } from './useI18n.ts';

export function pickLocaleText(
  locale: AppLocale,
  zh: string,
  en: string,
  ja: string,
  ko: string,
): string {
  switch (locale) {
    case 'en':
      return en;
    case 'ja':
      return ja;
    case 'ko':
      return ko;
    default:
      return zh;
  }
}

const CATEGORY_LABELS: Record<AppLocale, Record<TaskCategory, string>> = {
  'zh-CN': { work: '工作', study: '学习', life: '生活', entertainment: '娱乐' },
  en: { work: 'Work', study: 'Study', life: 'Life', entertainment: 'Leisure' },
  ja: { work: '仕事', study: '学習', life: '暮らし', entertainment: '娯楽' },
  ko: { work: '업무', study: '학습', life: '일상', entertainment: '여가' },
};

const PROJECT_STATUS_LABELS: Record<AppLocale, Record<ProjectStatus, string>> = {
  'zh-CN': { active: '进行中', paused: '暂歇', completed: '已完成', archived: '已归档' },
  en: { active: 'Active', paused: 'Paused', completed: 'Completed', archived: 'Archived' },
  ja: { active: '進行中', paused: '休止中', completed: '完了', archived: 'アーカイブ' },
  ko: { active: '진행 중', paused: '잠시 멈춤', completed: '완료됨', archived: '보관됨' },
};

const TASK_STATUS_LABELS: Record<AppLocale, Record<TaskStatus, string>> = {
  'zh-CN': { todo: '待办', doing: '进行中', done: '已完成' },
  en: { todo: 'To Do', doing: 'In Progress', done: 'Done' },
  ja: { todo: '未着手', doing: '進行中', done: '完了' },
  ko: { todo: '할 일', doing: '진행 중', done: '완료' },
};

const QUADRANT_INFO: Record<
  AppLocale,
  Record<TaskQuadrant, { title: string; hint: string }>
> = {
  'zh-CN': {
    do: { title: '重要且紧急', hint: '优先处理' },
    plan: { title: '重要不紧急', hint: '安排时间' },
    handle: { title: '紧急不重要', hint: '集中处理' },
    defer: { title: '不重要不紧急', hint: '稍后再看' },
  },
  en: {
    do: { title: 'Important & Urgent', hint: 'Do first' },
    plan: { title: 'Important, Not Urgent', hint: 'Schedule time' },
    handle: { title: 'Urgent, Not Important', hint: 'Batch quickly' },
    defer: { title: 'Neither Urgent nor Important', hint: 'Review later' },
  },
  ja: {
    do: { title: '重要かつ緊急', hint: '最優先で取り組む' },
    plan: { title: '重要だが緊急ではない', hint: '時間を確保する' },
    handle: { title: '緊急だが重要ではない', hint: 'まとめて片付ける' },
    defer: { title: '重要でも緊急でもない', hint: 'あとで見直す' },
  },
  ko: {
    do: { title: '중요하고 긴급함', hint: '최우선 처리' },
    plan: { title: '중요하지만 급하지 않음', hint: '시간 배정하기' },
    handle: { title: '급하지만 덜 중요함', hint: '모아서 빠르게 처리' },
    defer: { title: '급하지도 중요하지도 않음', hint: '나중에 다시 보기' },
  },
};

const REPEAT_LABELS: Record<AppLocale, Record<Frequency, string>> = {
  'zh-CN': {
    none: '不重复',
    daily: '每天',
    weekday: '工作日（周一至周五）',
    weekly: '每周',
    custom: '每隔几天',
  },
  en: {
    none: 'Does not repeat',
    daily: 'Daily',
    weekday: 'Weekdays (Mon–Fri)',
    weekly: 'Weekly',
    custom: 'Every N days',
  },
  ja: {
    none: '繰り返さない',
    daily: '毎日',
    weekday: '平日（月〜金）',
    weekly: '毎週',
    custom: '数日おき',
  },
  ko: {
    none: '반복 안 함',
    daily: '매일',
    weekday: '평일 (월~금)',
    weekly: '매주',
    custom: '며칠 간격',
  },
};

const HALL_CATEGORY_LABELS_I18N: Record<AppLocale, Record<PublicHabitCategory, string>> = {
  'zh-CN': { morning: '早起', study: '学习', fitness: '运动', reading: '阅读', life: '生活', other: '其他' },
  en: { morning: 'Early Bird', study: 'Study', fitness: 'Fitness', reading: 'Reading', life: 'Life', other: 'Other' },
  ja: { morning: '早起き', study: '学習', fitness: '運動', reading: '読書', life: '暮らし', other: 'その他' },
  ko: { morning: '아침 기상', study: '학습', fitness: '운동', reading: '독서', life: '일상', other: '기타' },
};

const HABIT_COLOR_LABELS_I18N: Record<AppLocale, Record<HabitColor, string>> = {
  'zh-CN': { ocean: '海盐蓝', amber: '暖琥珀', terracotta: '陶土橘', sage: '鼠尾草绿', lavender: '丁香紫' },
  en: { ocean: 'Sea Salt Blue', amber: 'Warm Amber', terracotta: 'Terracotta', sage: 'Sage Green', lavender: 'Lilac' },
  ja: { ocean: 'シーブルー', amber: 'アンバー', terracotta: 'テラコッタ', sage: 'セージグリーン', lavender: 'ラベンダー' },
  ko: { ocean: '씨솔트 블루', amber: '웜 앰버', terracotta: '테라코타', sage: '세이지 그린', lavender: '라벤더' },
};

const PROJECT_COLOR_LABELS_I18N: Record<AppLocale, Record<HabitColor, string>> = {
  'zh-CN': { ocean: '海蓝', amber: '琥珀', terracotta: '赤陶', sage: '青苔', lavender: '薰衣草' },
  en: { ocean: 'Ocean', amber: 'Amber', terracotta: 'Terracotta', sage: 'Moss', lavender: 'Lavender' },
  ja: { ocean: 'オーシャン', amber: 'アンバー', terracotta: 'テラコッタ', sage: 'モスグリーン', lavender: 'ラベンダー' },
  ko: { ocean: '오션 블루', amber: '앰버', terracotta: '테라코타', sage: '모스 그린', lavender: '라벤더' },
};

const HABIT_FREQUENCY_LABELS_I18N: Record<AppLocale, Record<HabitFrequency, string>> = {
  'zh-CN': { daily: '每天', weekdays: '工作日', weekly: '每周自选' },
  en: { daily: 'Daily', weekdays: 'Weekdays', weekly: 'Weekly Goal' },
  ja: { daily: '毎日', weekdays: '平日', weekly: '週ごとの目標' },
  ko: { daily: '매일', weekdays: '평일', weekly: '주간 자율 목표' },
};

const HABIT_STATUS_LABELS_I18N: Record<AppLocale, Record<HabitStatus, string>> = {
  'zh-CN': { active: '进行中', paused: '暂歇', archived: '已归档' },
  en: { active: 'Active', paused: 'Paused', archived: 'Archived' },
  ja: { active: '進行中', paused: '休止中', archived: 'アーカイブ' },
  ko: { active: '진행 중', paused: '잠시 멈춤', archived: '보관됨' },
};

const PROJECT_TEMPLATES_I18N: Record<AppLocale, Record<string, { name: string; summary: string }>> = {
  'zh-CN': {
    blank: { name: '空白项目', summary: '轻装出发，自由添加阶段与步骤' },
    'product-launch': { name: '产品开发上线', summary: '需求、实现、联调与上线回响四个阶段' },
    'study-sprint': { name: '学习备考冲刺', summary: '夯实基础、刷题演练、复盘查漏' },
    'trip-event': { name: '旅行活动筹备', summary: '路线预算、预订确认、行前打包与回味' },
  },
  en: {
    blank: { name: 'Blank Project', summary: 'Start light and add stages at your own pace' },
    'product-launch': { name: 'Product Launch', summary: 'Design, build, test, and ship calmly' },
    'study-sprint': { name: 'Study & Exam Sprint', summary: 'Core outline, practice sets, and review' },
    'trip-event': { name: 'Trip & Event Prep', summary: 'Itinerary, bookings, packing, and notes' },
  },
  ja: {
    blank: { name: '空白のプロジェクト', summary: '自由にフェーズとステップを組み立てる' },
    'product-launch': { name: 'プロダクト開発・公開', summary: '設計・実装・テストからリリースまで' },
    'study-sprint': { name: '学習・試験スプリント', summary: '基礎整理・演習・弱点復習の3段階' },
    'trip-event': { name: '旅行・イベント準備', summary: 'ルート計画・予約確認・持ち物リスト' },
  },
  ko: {
    blank: { name: '빈 프로젝트', summary: '가볍게 시작해 단계와 할 일을 자유롭게 구성' },
    'product-launch': { name: '프로덕트 개발 · 출시', summary: '기획, 구현, 테스트부터 배포 회고까지' },
    'study-sprint': { name: '학습 · 시험 스프린트', summary: '개념 정리, 실전 연습, 오답 복습 3단계' },
    'trip-event': { name: '여행 · 행사 준비', summary: '일정·예산, 예약 확인, 짐 챙기기 체크리스트' },
  },
};

export function useWorkspaceI18n() {
  const state = useLocaleState();
  const locale = state.locale;

  function tx(zh: string, en: string, ja: string, ko: string): string {
    return pickLocaleText(locale.value, zh, en, ja, ko);
  }

  const categoryLabelsMap = computed(() => CATEGORY_LABELS[locale.value]);
  const categoryOptionsList = computed(() =>
    (['work', 'study', 'life', 'entertainment'] as const).map((value) => ({
      value,
      label: CATEGORY_LABELS[locale.value][value],
    })),
  );

  const projectStatusMap = computed(() => PROJECT_STATUS_LABELS[locale.value]);
  const taskStatusMap = computed(() => TASK_STATUS_LABELS[locale.value]);
  const quadrantMap = computed(() => QUADRANT_INFO[locale.value]);
  const hallCategoryLabelsMap = computed(() => HALL_CATEGORY_LABELS_I18N[locale.value]);
  const habitColorLabelsMap = computed(() => HABIT_COLOR_LABELS_I18N[locale.value]);
  const projectColorLabelsMap = computed(() => PROJECT_COLOR_LABELS_I18N[locale.value]);
  const habitFrequencyLabelsMap = computed(() => HABIT_FREQUENCY_LABELS_I18N[locale.value]);
  const habitStatusLabelsMap = computed(() => HABIT_STATUS_LABELS_I18N[locale.value]);
  const projectTemplatesMap = computed(() => PROJECT_TEMPLATES_I18N[locale.value]);
  const repeatOptionsList = computed(() =>
    (['none', 'daily', 'weekday', 'weekly', 'custom'] as const).map((value) => ({
      value,
      label: REPEAT_LABELS[locale.value][value],
    })),
  );

  const homeMarketingPath = computed(() => publicPathFor(locale.value, '/'));
  const shortWeekdays = computed(() => shortWeekdaysFor(locale.value));

  function fmtHallCapacity(memberCount: number, maxMembers: number): string {
    if (maxMembers <= 0) {
      return tx(`${memberCount} 人参与`, `${memberCount} joined`, `${memberCount} 人参加中`, `${memberCount}명 참여 중`);
    }
    return tx(`${memberCount} / ${maxMembers} 人`, `${memberCount} / ${maxMembers}`, `${memberCount} / ${maxMembers} 人`, `${memberCount} / ${maxMembers}명`);
  }

  function fmtHallDisplayName(nickname?: string, username?: string): string {
    const nick = (nickname ?? '').trim();
    if (nick) return nick;
    const user = (username ?? '').trim();
    return user ? `@${user}` : tx('伙伴', 'Member', 'メンバー', '멤버');
  }

  function fmtHabitFrequencyCaption(habit: Habit): string {
    if (habit.frequency === 'weekdays') return tx('工作日', 'Weekdays', '平日', '평일');
    if (habit.frequency === 'weekly') {
      return tx(`每周 ${habit.weeklyTarget} 天`, `${habit.weeklyTarget}d / week`, `週 ${habit.weeklyTarget} 日`, `주 ${habit.weeklyTarget}일`);
    }
    return tx('每天', 'Daily', '毎日', '매일');
  }

  function fmtNextHabitMilestoneHint(totalDays: number): string {
    for (const threshold of HABIT_MILESTONE_THRESHOLDS) {
      if (totalDays < threshold) {
        const diff = threshold - totalDays;
        return tx(
          `距 ${threshold} 天回响还差 ${diff} 天`,
          `${diff}d to ${threshold}-day milestone`,
          `${threshold}日達成まであと${diff}日`,
          `${threshold}일 울림까지 ${diff}일 남음`,
        );
      }
    }
    return tx('已点亮百日回响', '100-day milestone lit!', '100日マイルストーン達成', '100일 울림 달성');
  }

  function fmtRewardProgress(ws: Workspace, reward: Reward): RewardProgress {
    const base = rewardProgress(ws, reward);
    if (locale.value === 'zh-CN') return base;
    if (reward.targetKind === 'habit') {
      const habit = reward.targetId ? (ws.habits ?? []).find((h) => h.id === reward.targetId) : undefined;
      const targetName =
        habit?.title ?? (reward.targetTitle || tx('已删除的习惯', 'Deleted habit', '削除済みの習慣', '삭제된 습관'));
      const label =
        reward.status === 'redeemed'
          ? tx(`达成 ${base.target} 天`, `Reached ${base.target} days`, `${base.target}日達成`, `${base.target}일 달성`)
          : base.unlocked
            ? tx(`已达标 ${base.current} / ${base.target} 天`, `Goal met · ${base.current} / ${base.target} days`, `目標達成 ${base.current} / ${base.target} 日`, `목표 달성 ${base.current} / ${base.target}일`)
            : tx(`已打卡 ${base.current} / ${base.target} 天`, `Checked in ${base.current} / ${base.target} days`, `${base.current} / ${base.target} 日達成`, `${base.current} / ${base.target}일 인증`);
      return { ...base, targetName, label };
    }
    const project = reward.targetId ? ws.projects.find((p) => p.id === reward.targetId) : undefined;
    const targetName =
      project?.title ?? (reward.targetTitle || tx('已删除的项目', 'Deleted project', '削除済みのプロジェクト', '삭제된 프로젝트'));
    let label: string;
    if (reward.status === 'redeemed' && !project) {
      label = tx('项目已完成', 'Project completed', 'プロジェクト完了', '프로젝트 완료');
    } else if (project?.status === 'completed') {
      label = tx('项目已完成，可兑现', 'Project completed · Ready to redeem', 'プロジェクト完了・交換可能', '프로젝트 완료 · 교환 가능');
    } else if (base.label.startsWith('项目进度')) {
      label = tx(`项目进度 ${base.current} / ${base.target} 件`, `Progress ${base.current} / ${base.target} tasks`, `進捗 ${base.current} / ${base.target} 件`, `진행도 ${base.current} / ${base.target}개`);
    } else {
      label = tx('等待项目标记完成', 'Awaiting project completion', 'プロジェクト完了待ち', '프로젝트 완료 대기');
    }
    return { ...base, targetName, label };
  }

  return {
    ...state,
    tx,
    homeMarketingPath,
    shortWeekdays,
    categoryLabelsMap,
    categoryOptionsList,
    projectStatusMap,
    taskStatusMap,
    quadrantMap,
    hallCategoryLabelsMap,
    habitColorLabelsMap,
    projectColorLabelsMap,
    habitFrequencyLabelsMap,
    habitStatusLabelsMap,
    projectTemplatesMap,
    repeatOptionsList,
    fmtHallCapacity,
    fmtHallDisplayName,
    fmtHabitFrequencyCaption,
    fmtNextHabitMilestoneHint,
    fmtRewardProgress,
    fmtMonthDay: (d: Date) => formatMonthDay(d, locale.value),
    fmtYearMonth: (d: Date) => formatYearMonth(d, locale.value),
    fmtWeekdayLong: (d: Date) => formatWeekdayLong(d, locale.value),
    fmtClock: (ms: number) => formatClockHm(ms, locale.value),
  };
}
