import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createServerClient } from '../src/api/serverClient.ts';
import type { Session, SessionStorage } from '../src/api/serverClient.ts';

function createMemoryStorage(initial: Session): SessionStorage {
  let current: Session | null = initial;
  return {
    read: () => current,
    write: (next) => {
      current = next;
    },
  };
}

test('Web serverClient 支持小队组队打卡、共享任务与共同心愿全套接口并透传 409 业务提示', async () => {
  const session: Session = {
    id: 'sess-team-1',
    user: { id: '1', username: 'hua', nickname: '小花' },
    tokens: {
      accessToken: 'tok-1',
      refreshToken: 'ref-1',
      tokenType: 'Bearer',
      accessExpiresAt: new Date(Date.now() + 3600_000).toISOString(),
      refreshExpiresAt: new Date(Date.now() + 86_400_000).toISOString(),
    },
  };

  const calls: string[] = [];
  const sampleDetail = {
    team: {
      id: 'tm_1',
      name: '早起小分队',
      motto: '一起坚持',
      inviteCode: 'E7K9M2',
      myRole: 'owner',
      memberCount: 2,
      checkedInTodayCount: 1,
      pendingTaskCount: 1,
      unlockedRewardCount: 0,
    },
    day: '2026-12-18',
    members: [],
    habits: [],
    tasks: [],
    rewards: [],
    echoes: [],
  };

  const client = createServerClient({
    baseURL: 'https://api.example.com/api/v1',
    storage: createMemoryStorage(session),
    fetcher: async (input, init) => {
      const url = String(input);
      const method = init?.method ?? 'GET';
      calls.push(`${method} ${url}`);
      if (url.endsWith('/teams/join') && method === 'POST') {
        return new Response(
          JSON.stringify({ code: 40009, message: '小队已满 12 人，暂时无法加入' }),
          { status: 409, headers: { 'Content-Type': 'application/json' } },
        );
      }
      if (url.includes('/teams/my-tasks')) {
        return new Response(
          JSON.stringify({
            code: 0,
            message: 'ok',
            data: {
              items: [
                {
                  teamId: 'tm_1',
                  teamName: '早起小分队',
                  task: {
                    id: 'tt_1',
                    title: '订营地',
                    note: '',
                    status: 'todo',
                    scheduledOn: '2026-12-18',
                    assigneeUserId: '1',
                    assigneeName: '小花',
                    completedByUserId: null,
                    completedByName: null,
                    completedAt: null,
                    createdBy: '1',
                    version: 1,
                  },
                },
              ],
            },
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        );
      }
      if (url.includes('/teams?day=')) {
        return new Response(
          JSON.stringify({ code: 0, message: 'ok', data: { teams: [sampleDetail.team] } }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        );
      }
      return new Response(
        JSON.stringify({ code: 0, message: 'ok', data: sampleDetail }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    },
  });

  const created = await client.createTeam({ name: '早起小分队', motto: '一起坚持', day: '2026-12-18' });
  assert.equal(created.team.inviteCode, 'E7K9M2');

  const list = await client.listTeams('2026-12-18');
  assert.equal(list.length, 1);

  const myTasks = await client.listMyTeamTasks('2026-12-18');
  assert.equal(myTasks.length, 1);
  assert.equal(myTasks[0]!.task.title, '订营地');

  await client.checkInTeamHabit('tm_1', 'th_1', '2026-12-18');
  await client.echoTeamHabitCheckin('tm_1', 'th_1', { targetUserId: '2', day: '2026-12-18' });
  await client.redeemTeamReward('tm_1', 'tr_1', { day: '2026-12-18', note: '开心' });

  await assert.rejects(
    () => client.joinTeam({ inviteCode: 'FULL99', day: '2026-12-18' }),
    /小队已满 12 人/,
  );

  assert.ok(calls.some((c) => c.includes('POST https://api.example.com/api/v1/teams/tm_1/habits/th_1/checkin')));
  assert.ok(calls.some((c) => c.includes('POST https://api.example.com/api/v1/teams/tm_1/habits/th_1/echo')));
  assert.ok(calls.some((c) => c.includes('POST https://api.example.com/api/v1/teams/tm_1/rewards/tr_1/redeem')));
});
