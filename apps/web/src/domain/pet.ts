import type { Workspace } from './model.ts';
import type { FocusSession, FocusState } from './pomodoro.ts';

export type PetState = 'idle' | 'focus' | 'happy' | 'celebrate' | 'tired' | 'encourage';
export interface PetFeedback { state: PetState; expiresAt: number }
export const petLabels: Record<PetState,string> = {idle:'安静陪伴',focus:'一起专注',happy:'小小开心',celebrate:'值得庆祝',tired:'歇一会儿',encourage:'温柔鼓励'};
export const petMessages: Record<PetState,string> = {idle:'一件一件来，我陪着你。',focus:'我在旁边，陪你做眼前这件事。',happy:'又完成一件事，真好。',celebrate:'这一步，值得好好开心一下。',tired:'歇一会儿，按自己的节奏来。',encourage:'不着急，从一件小事开始就好。'};

export function completionFeedback(before: Workspace, after: Workspace): 'happy'|'celebrate'|null {
  const previous = new Map(before.tasks.map(task=>[task.id,task]));
  const completed = after.tasks.filter(task=>previous.has(task.id) && previous.get(task.id)!.status!=='done' && task.status==='done');
  if(completed.some(task=>task.important || task.kind==='stage')) return 'celebrate';
  return completed.length ? 'happy' : null;
}
export function focusFeedback(before: FocusState, after: FocusState): 'tired'|null {
  const session=before.session;
  if(!session || session.status==='completed' || session.mode==='break' || after.session?.id!==session.id || after.session.status!=='completed')return null;
  return after.records.some(record=>record.id===session.id && !before.records.some(old=>old.id===record.id))?'tired':null;
}
export function resolvePetState(session: FocusSession|null, feedback: PetFeedback|null, now: number): PetState {
  const transient=feedback && now<feedback.expiresAt ? feedback.state : null;
  if(transient==='happy' || transient==='celebrate')return transient;
  if(session && session.status!=='completed')return session.status==='paused' || session.mode==='break'?'tired':'focus';
  return transient || 'idle';
}
