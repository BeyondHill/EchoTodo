<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { useDialogFocus } from './useDialogFocus.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import { searchWorkspace } from '../domain/planner.ts';
import type { Task } from '../domain/model.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const emit = defineEmits<{ close: []; edit: [task: Task] }>();
const store = useWorkspace();
const { tx, taskStatusMap } = useWorkspaceI18n();
const dialog = useDialogFocus();
const query = ref('');
const limit = ref(40);
watch(query, () => (limit.value = 40));
const results = computed(() => searchWorkspace(store.state, query.value));
const projects = computed(() => new Map(store.state.projects.map((p) => [p.id, p.title])));
function openFirst(event: KeyboardEvent) {
  if (!event.isComposing) dialog.value?.querySelector<HTMLElement>('.search-row')?.click();
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="emit('close')" @keydown.esc="emit('close')">
    <section ref="dialog" role="dialog" aria-modal="true" aria-labelledby="search-title" class="dialog search-dialog">
      <header>
        <h2 id="search-title">{{ tx('全局搜索', 'Quick Search', '全体検索', '전체 검색') }}</h2>
        <button class="icon-button" :aria-label="tx('关闭搜索', 'Close', '閉じる', '닫기')" @click="emit('close')">×</button>
      </header>
      <label class="field">
        <input
          v-model="query"
          type="search"
          :aria-label="tx('搜索工作区', 'Search workspace', '検索', '검색')"
          :placeholder="tx('搜索任务、说明或项目', 'Search tasks, notes, or projects…', 'タスク・メモ・プロジェクトを検索…', '할 일, 메모 또는 프로젝트 검색…')"
          @keydown.enter.prevent="openFirst"
        />
      </label>
      <p v-if="!query.trim()" class="muted">
        {{
          tx(
            '包括已完成任务和归档项目。按 Enter 打开第一条结果。',
            'Includes completed tasks and archived projects. Press Enter to open the top result.',
            '完了タスクやアーカイブも含めて検索します。Enterで先頭を開きます。',
            '완료된 할 일과 보관된 프로젝트도 함께 검색됩니다. Enter로 첫 결과를 엽니다.',
          )
        }}
      </p>
      <p v-else-if="!results.tasks.length && !results.projects.length" class="muted" role="status">
        {{ tx('没有匹配的内容，试试更短的关键词。', 'No matches found — try a shorter keyword.', '一致する項目がありません。', '일치하는 항목이 없습니다.') }}
      </p>
      <div v-else class="search-results">
        <h3 v-if="results.projects.length">{{ tx('项目', 'Projects', 'プロジェクト', '프로젝트') }} · {{ results.projects.length }}</h3>
        <RouterLink
          v-for="p in results.projects.slice(0, limit)"
          :key="p.id"
          class="search-row"
          :to="'/projects/' + encodeURIComponent(p.id)"
          @click="emit('close')"
        >
          <strong>{{ p.title }}</strong>
          <small>{{ p.status === 'archived' ? tx('已归档', 'Archived', 'アーカイブ', '보관됨') : tx('查看项目', 'Open', '開く', '열기') }} →</small>
        </RouterLink>
        <h3 v-if="results.tasks.length">{{ tx('任务', 'Tasks', 'タスク', '할 일') }} · {{ results.tasks.length }}</h3>
        <button v-for="task in results.tasks.slice(0, limit)" :key="task.id" class="search-row" @click="emit('edit', task)">
          <span>
            <strong>{{ task.title }}</strong>
            <small>{{ projects.get(task.projectId || '') || tx('个人待办', 'Personal', '個人タスク', '개인 할 일') }} · {{ task.scheduledOn || task.startOn || tx('未安排', 'Inbox', '未定', '대기함') }}</small>
          </span>
          <small>{{ taskStatusMap[task.status] }}</small>
        </button>
        <button v-if="Math.max(results.projects.length, results.tasks.length) > limit" class="text-button mt-3" @click="limit += 40">
          {{ tx('查看更多', 'Show more', 'もっと見る', '더 보기') }}
        </button>
      </div>
    </section>
  </div>
</template>
