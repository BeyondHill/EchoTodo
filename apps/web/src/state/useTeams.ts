import { defineStore } from 'pinia';
import { ref, shallowRef, watch } from 'vue';
import type { MyTeamProjectItem, MyTeamTaskItem, TeamDetail, TeamProjectStatus, TeamSummary, TeamTaskStatus } from '../domain/teams.ts';
import { localDate } from '../domain/views.ts';
import { useAccount } from './useAccount.ts';

export const useTeams = defineStore('teams', () => {
  const account = useAccount();
  const teams = shallowRef<TeamSummary[]>([]);
  const activeTeam = shallowRef<TeamDetail | null>(null);
  const myTasks = shallowRef<MyTeamTaskItem[]>([]);
  const myProjects = shallowRef<MyTeamProjectItem[]>([]);
  const loading = ref(false);
  const busy = ref(false);
  const error = ref('');
  const notice = ref('');

  function clear() {
    teams.value = [];
    activeTeam.value = null;
    myTasks.value = [];
    myProjects.value = [];
    loading.value = false;
    busy.value = false;
    error.value = '';
    notice.value = '';
  }

  watch(
    () => account.sessionId,
    (sid) => {
      clear();
      if (sid && account.user) {
        void refreshMyTasks(localDate());
        void refreshMyProjects(localDate());
      }
    },
  );

  function syncSummary(summary: TeamSummary) {
    const exists = teams.value.some((t) => t.id === summary.id);
    teams.value = exists
      ? teams.value.map((t) => (t.id === summary.id ? summary : t))
      : [...teams.value, summary];
  }

  function msg(err: unknown, fallback: string): string {
    return err instanceof Error ? err.message : fallback;
  }

  async function refreshMyTasks(day = localDate()) {
    const sid = account.sessionId;
    if (!sid || !account.user) {
      myTasks.value = [];
      return;
    }
    try {
      const items = await account.client.listMyTeamTasks(day, sid);
      if (account.sessionId !== sid) return;
      myTasks.value = items;
    } catch {
      /* keep Today view smooth */
    }
  }

  async function refreshMyProjects(day = localDate()) {
    const sid = account.sessionId;
    if (!sid || !account.user) {
      myProjects.value = [];
      return;
    }
    try {
      const items = await account.client.listMyTeamProjects(day, sid);
      if (account.sessionId !== sid) return;
      myProjects.value = items;
    } catch {
      /* keep Projects view smooth */
    }
  }

  async function refreshAll(day = localDate(), selectTeamId?: string) {
    const sid = account.sessionId;
    if (!sid || !account.user) {
      clear();
      return;
    }
    loading.value = true;
    error.value = '';
    try {
      const list = await account.client.listTeams(day, sid);
      if (account.sessionId !== sid) return;
      teams.value = list;
      const targetId =
        selectTeamId ??
        (activeTeam.value && list.some((t) => t.id === activeTeam.value!.team.id)
          ? activeTeam.value.team.id
          : (list[0]?.id ?? null));
      if (targetId) {
        const detail = await account.client.getTeamDetail(targetId, day, sid);
        if (account.sessionId !== sid) return;
        activeTeam.value = detail;
      } else {
        activeTeam.value = null;
      }
      const [tasksRes, projectsRes] = await Promise.all([
        account.client.listMyTeamTasks(day, sid),
        account.client.listMyTeamProjects(day, sid),
      ]);
      if (account.sessionId !== sid) return;
      myTasks.value = tasksRes;
      myProjects.value = projectsRes;
    } catch (e) {
      if (account.sessionId === sid) error.value = msg(e, '读取小队失败');
    } finally {
      if (account.sessionId === sid) loading.value = false;
    }
  }

  async function selectTeam(teamId: string, day = localDate()) {
    const sid = account.sessionId;
    if (!sid) return;
    loading.value = true;
    error.value = '';
    try {
      const detail = await account.client.getTeamDetail(teamId, day, sid);
      if (account.sessionId !== sid) return;
      activeTeam.value = detail;
      syncSummary(detail.team);
    } catch (e) {
      if (account.sessionId === sid) error.value = msg(e, '读取小队详情失败');
    } finally {
      if (account.sessionId === sid) loading.value = false;
    }
  }

  async function runDetailMutation(
    day: string,
    work: (sid: string) => Promise<TeamDetail>,
    options: { successNotice?: string; reloadMyTasks?: boolean; reloadMyProjects?: boolean } = {},
  ): Promise<boolean> {
    const sid = account.sessionId;
    if (!sid || busy.value) return false;
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      const detail = await work(sid);
      if (account.sessionId !== sid) return false;
      activeTeam.value = detail;
      syncSummary(detail.team);
      if (options.reloadMyTasks) {
        myTasks.value = await account.client.listMyTeamTasks(day, sid);
      }
      if (options.reloadMyProjects) {
        myProjects.value = await account.client.listMyTeamProjects(day, sid);
      }
      if (options.successNotice) notice.value = options.successNotice;
      return true;
    } catch (e) {
      if (account.sessionId === sid) error.value = msg(e, '小队操作失败');
      return false;
    } finally {
      if (account.sessionId === sid) busy.value = false;
    }
  }

  async function createTeam(name: string, motto: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.createTeam({ name, motto, day }, sid),
      { successNotice: '小队已创建，快把邀请码发给搭子吧' },
    );
  }

  async function joinTeam(inviteCode: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.joinTeam({ inviteCode, day }, sid),
      { successNotice: '已加入小队', reloadMyTasks: true, reloadMyProjects: true },
    );
  }

  async function updateTeam(teamId: string, name: string, motto: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.updateTeam(teamId, { name, motto, day }, sid),
      { successNotice: '小队资料已更新' },
    );
  }

  async function rotateInviteCode(teamId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.rotateTeamInviteCode(teamId, day, sid),
      { successNotice: '邀请码已刷新' },
    );
  }

  async function leaveOrDeleteTeam(teamId: string, isDelete: boolean, day = localDate()) {
    const sid = account.sessionId;
    if (!sid || busy.value) return false;
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      if (isDelete) await account.client.deleteTeam(teamId, sid);
      else await account.client.leaveTeam(teamId, sid);
      if (account.sessionId !== sid) return false;
      teams.value = teams.value.filter((t) => t.id !== teamId);
      activeTeam.value = null;
      if (teams.value.length) {
        const nextDetail = await account.client.getTeamDetail(teams.value[0]!.id, day, sid);
        if (account.sessionId !== sid) return false;
        activeTeam.value = nextDetail;
      }
      const [tasksRes, projectsRes] = await Promise.all([
        account.client.listMyTeamTasks(day, sid),
        account.client.listMyTeamProjects(day, sid),
      ]);
      if (account.sessionId !== sid) return false;
      myTasks.value = tasksRes;
      myProjects.value = projectsRes;
      notice.value = isDelete ? '小队已解散' : '已退出小队';
      return true;
    } catch (e) {
      if (account.sessionId === sid) error.value = msg(e, '操作失败');
      return false;
    } finally {
      if (account.sessionId === sid) busy.value = false;
    }
  }

  async function removeMember(teamId: string, userId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.removeTeamMember(teamId, userId, day, sid),
      { successNotice: '已移除成员' },
    );
  }

  async function createHabit(
    teamId: string,
    input: { title: string; note?: string; color?: string },
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.createTeamHabit(teamId, { ...input, day }, sid),
      { successNotice: '已添加组队习惯' },
    );
  }

  async function deleteHabit(teamId: string, habitId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.deleteTeamHabit(teamId, habitId, day, sid),
    );
  }

  async function checkInHabit(teamId: string, habitId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.checkInTeamHabit(teamId, habitId, day, sid),
      { successNotice: '今日小队打卡已点亮 ✨' },
    );
  }

  async function echoCheckin(
    teamId: string,
    habitId: string,
    targetUserId: string,
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.echoTeamHabitCheckin(teamId, habitId, { targetUserId, day }, sid),
      { successNotice: '已送出一个温暖回响 ✨' },
    );
  }

  async function createProject(
    teamId: string,
    input: {
      title: string;
      description?: string;
      color?: string;
      startOn?: string | null;
      dueOn?: string | null;
      notes?: string;
      initialTasks?: { title: string; stageTitle?: string; status?: 'todo' | 'doing' | 'done'; dueOn?: string | null }[];
    },
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.createTeamProject(teamId, { ...input, day }, sid),
      { successNotice: '已创建小队协作项目', reloadMyProjects: true },
    );
  }

  async function launchCollaborativeProject(
    input: {
      existingTeamId?: string | null;
      newTeamName?: string;
      title: string;
      description?: string;
      color?: string;
      startOn?: string | null;
      dueOn?: string | null;
      notes?: string;
      initialTasks?: { title: string; stageTitle?: string; status?: 'todo' | 'doing' | 'done'; dueOn?: string | null }[];
    },
    day = localDate(),
  ): Promise<{ teamId: string; projectId: string; inviteCode: string; teamName: string } | null> {
    const sid = account.sessionId;
    if (!sid || busy.value) return null;
    busy.value = true;
    error.value = '';
    notice.value = '';
    try {
      let targetTeamId = input.existingTeamId?.trim() || '';
      let inviteCode = '';
      let teamName = '';
      if (!targetTeamId) {
        const createdTeam = await account.client.createTeam(
          {
            name: (input.newTeamName?.trim() || input.title.trim()).slice(0, 60),
            motto: `「${input.title.trim()}」协作小组`,
            day,
          },
          sid,
        );
        if (account.sessionId !== sid) return null;
        targetTeamId = createdTeam.team.id;
        inviteCode = createdTeam.team.inviteCode;
        teamName = createdTeam.team.name;
        syncSummary(createdTeam.team);
      }
      const detail = await account.client.createTeamProject(
        targetTeamId,
        {
          title: input.title,
          description: input.description,
          color: input.color,
          startOn: input.startOn,
          dueOn: input.dueOn,
          notes: input.notes,
          initialTasks: input.initialTasks,
          day,
        },
        sid,
      );
      if (account.sessionId !== sid) return null;
      activeTeam.value = detail;
      syncSummary(detail.team);
      myProjects.value = await account.client.listMyTeamProjects(day, sid);
      inviteCode = inviteCode || detail.team.inviteCode;
      teamName = teamName || detail.team.name;
      const createdProj = detail.projects.find((p) => p.title === input.title.trim()) ?? detail.projects[0];
      notice.value = `协作项目已创建，邀请码：${inviteCode}`;
      return {
        teamId: detail.team.id,
        projectId: createdProj?.id ?? '',
        inviteCode,
        teamName,
      };
    } catch (e) {
      if (account.sessionId === sid) error.value = msg(e, '创建协作项目失败');
      return null;
    } finally {
      if (account.sessionId === sid) busy.value = false;
    }
  }

  async function updateProject(
    teamId: string,
    projectId: string,
    input: {
      title?: string;
      description?: string;
      color?: string;
      status?: TeamProjectStatus;
      startOn?: string | null;
      clearStartOn?: boolean;
      dueOn?: string | null;
      clearDueOn?: boolean;
      notes?: string;
    },
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.updateTeamProject(teamId, projectId, { ...input, day }, sid),
      { successNotice: '协作项目已更新', reloadMyProjects: true },
    );
  }

  async function deleteProject(teamId: string, projectId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.deleteTeamProject(teamId, projectId, day, sid),
      { successNotice: '已删除协作项目', reloadMyProjects: true },
    );
  }

  async function createTask(
    teamId: string,
    input: {
      projectId?: string | null;
      title: string;
      note?: string;
      stageTitle?: string;
      scheduledOn?: string | null;
      dueOn?: string | null;
      assignToMe?: boolean;
    },
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.createTeamTask(teamId, { ...input, day }, sid),
      {
        successNotice: '已添加共享任务',
        reloadMyTasks: !!input.assignToMe,
        reloadMyProjects: !!input.projectId,
      },
    );
  }

  async function updateTask(
    teamId: string,
    taskId: string,
    input: {
      projectId?: string | null;
      clearProjectId?: boolean;
      title?: string;
      note?: string;
      stageTitle?: string;
      scheduledOn?: string | null;
      clearScheduledOn?: boolean;
      dueOn?: string | null;
      clearDueOn?: boolean;
      claim?: boolean;
      unclaim?: boolean;
      status?: TeamTaskStatus;
    },
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.updateTeamTask(teamId, taskId, { ...input, day }, sid),
      { reloadMyTasks: true, reloadMyProjects: true },
    );
  }

  async function deleteTask(teamId: string, taskId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.deleteTeamTask(teamId, taskId, day, sid),
      { reloadMyTasks: true, reloadMyProjects: true },
    );
  }

  async function createReward(
    teamId: string,
    input: {
      title: string;
      note?: string;
      targetKind: 'habit_checkins' | 'tasks_done';
      habitId?: string | null;
      targetCount: number;
    },
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.createTeamReward(teamId, { ...input, day }, sid),
      { successNotice: '已设定小队共同心愿' },
    );
  }

  async function redeemReward(
    teamId: string,
    rewardId: string,
    note?: string,
    day = localDate(),
  ) {
    return runDetailMutation(
      day,
      (sid) => account.client.redeemTeamReward(teamId, rewardId, { day, note }, sid),
      { successNotice: '全队心愿已兑现 ✨' },
    );
  }

  async function deleteReward(teamId: string, rewardId: string, day = localDate()) {
    return runDetailMutation(
      day,
      (sid) => account.client.deleteTeamReward(teamId, rewardId, day, sid),
    );
  }

  return {
    teams,
    activeTeam,
    myTasks,
    myProjects,
    loading,
    busy,
    error,
    notice,
    clear,
    refreshMyTasks,
    refreshMyProjects,
    refreshAll,
    selectTeam,
    createTeam,
    joinTeam,
    updateTeam,
    rotateInviteCode,
    leaveOrDeleteTeam,
    removeMember,
    createHabit,
    deleteHabit,
    checkInHabit,
    echoCheckin,
    createProject,
    launchCollaborativeProject,
    updateProject,
    deleteProject,
    createTask,
    updateTask,
    deleteTask,
    createReward,
    redeemReward,
    deleteReward,
  };
});
