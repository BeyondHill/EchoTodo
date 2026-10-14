import type { Workspace } from './model.ts';
import type { Session } from '../api/serverClient.ts';
import type { ServerSnapshot, ServerWorkspace } from './serverWorkspace.ts';
import { toServerWorkspace, readServerSnapshot } from './serverWorkspace.ts';
export interface TransferTicket {direction:'upload'|'download';sessionId:string;username:string;localRevision:number;local:ServerWorkspace;remote:ServerSnapshot}
export interface TransferOptions {
  session:()=>Session|null;local:()=>Workspace;
  getRemote:()=>Promise<ServerSnapshot>;
  saveRemote:(workspace:ServerWorkspace,revision:number)=>Promise<ServerSnapshot>;
  backupRemote:(userId:string,snapshot:ServerSnapshot)=>Promise<void>;
  replaceLocal:(workspace:ServerWorkspace,expectedRevision:number)=>Promise<void>;
}
export function createWorkspaceTransfer(options:TransferOptions) {
  function check(ticket:TransferTicket):Session {
    const session=options.session();
    if(!session || session.id!==ticket.sessionId)throw new Error('登录账号已变化，请重新查看云端数据');
    if(options.local().revision!==ticket.localRevision)throw new Error('本地记录已有更新，请重新查看同步预览；没有覆盖数据');
    return session;
  }
  return {
    prepare:async (direction:'upload'|'download'):Promise<TransferTicket>=>{
      const session=options.session();if(!session)throw new Error('请先登录');
      const remote=readServerSnapshot(await options.getRemote());
      if(options.session()?.id!==session.id)throw new Error('登录账号已变化，请重新操作');
      const local=options.local();
      return {direction,sessionId:session.id,username:session.user.username,localRevision:local.revision,local:toServerWorkspace(local),remote};
    },
    confirm:async (ticket:TransferTicket):Promise<ServerSnapshot>=>{
      const session=check(ticket);
      if(ticket.direction==='upload') {
        await options.backupRemote(session.user.id,ticket.remote);
        check(ticket);
        return options.saveRemote(ticket.local,ticket.remote.serverRevision);
      }
      await options.replaceLocal(ticket.remote.workspace,ticket.localRevision);
      return ticket.remote;
    },
  };
}
