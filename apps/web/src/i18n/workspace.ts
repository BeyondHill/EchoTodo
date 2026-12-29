import { computed } from 'vue';
import type { ProjectStatus, TaskCategory, TaskStatus } from '../domain/model.ts';
import type { Frequency } from '../domain/planner.ts';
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
  const repeatOptionsList = computed(() =>
    (['none', 'daily', 'weekday', 'weekly', 'custom'] as const).map((value) => ({
      value,
      label: REPEAT_LABELS[locale.value][value],
    })),
  );

  const homeMarketingPath = computed(() => publicPathFor(locale.value, '/'));
  const shortWeekdays = computed(() => shortWeekdaysFor(locale.value));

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
    repeatOptionsList,
    fmtMonthDay: (d: Date) => formatMonthDay(d, locale.value),
    fmtYearMonth: (d: Date) => formatYearMonth(d, locale.value),
    fmtWeekdayLong: (d: Date) => formatWeekdayLong(d, locale.value),
    fmtClock: (ms: number) => formatClockHm(ms, locale.value),
  };
}
