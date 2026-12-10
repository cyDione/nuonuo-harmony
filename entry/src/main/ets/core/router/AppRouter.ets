import { NavRouteParam, SecondaryRoutes } from '../api/Models';

/**
 * Navigation stack coordinator for HdsNavigation / HdsNavDestination.
 * Tracks reactive stackDepth so root HdsTabs can cleanly animate hide/show on push/pop.
 */
@ObservedV2
export class AppRouter {
  private static instance: AppRouter | null = null;

  public readonly pathStack: NavPathStack = new NavPathStack();
  @Trace public stackDepth: number = 0;
  @Trace public currentRoute: string = '';

  public static get(): AppRouter {
    if (AppRouter.instance === null) {
      AppRouter.instance = new AppRouter();
    }
    return AppRouter.instance;
  }

  public push(routeName: string, param?: NavRouteParam, animated: boolean = true): void {
    const payload: NavRouteParam = param !== undefined
      ? param
      : { conversationId: '', title: '' };
    this.pathStack.pushPathByName(routeName, payload, animated);
    this.syncState();
  }

  public replace(routeName: string, param?: NavRouteParam, animated: boolean = true): void {
    const payload: NavRouteParam = param !== undefined
      ? param
      : { conversationId: '', title: '' };
    this.pathStack.replacePathByName(routeName, payload, animated);
    this.syncState();
  }

  public pop(animated: boolean = true): void {
    if (this.pathStack.size() > 0) {
      this.pathStack.pop(animated);
    }
    this.syncState();
  }

  public clear(animated: boolean = false): void {
    if (this.pathStack.size() > 0) {
      this.pathStack.clear(animated);
    }
    this.syncState();
  }

  public syncState(): void {
    const names: Array<string> = this.pathStack.getAllPathName();
    this.stackDepth = names.length;
    this.currentRoute = names.length > 0 ? names[names.length - 1] : '';
  }

  public openSettings(): void {
    this.push(SecondaryRoutes.SETTINGS, { conversationId: '', title: '设置' });
  }

  public openConnectServer(title: string = '连接服务端'): void {
    this.push(SecondaryRoutes.CONNECT, { conversationId: '', title: title });
  }

  public openSideChat(conversationId: string, title: string): void {
    this.push(SecondaryRoutes.SIDE_CHAT, {
      conversationId: conversationId,
      title: title.trim().length > 0 ? title : '侧聊'
    });
  }

  public openArtifactPreview(
    artifactId: string,
    title: string,
    fileSize?: number,
    mime?: string
  ): void {
    this.push(SecondaryRoutes.ARTIFACT_PREVIEW, {
      conversationId: '',
      title: title,
      artifactId: artifactId,
      fileSize: fileSize,
      mime: mime
    });
  }

  public openMoodDetail(): void {
    this.push(SecondaryRoutes.MOOD_DETAIL, { conversationId: '', title: '个性与心境' });
  }

  public openMemories(): void {
    this.push(SecondaryRoutes.MEMORIES, { conversationId: '', title: '长期记忆' });
  }

  public openBrowserTakeover(
    browserKey: string,
    reason?: string,
    initialUrl?: string,
    initialHasDesktop?: boolean,
    initialComputerId?: string,
    ticketId?: string
  ): void {
    this.push(SecondaryRoutes.BROWSER_TAKEOVER, {
      conversationId: '',
      title: '接管浏览器',
      browserKey: browserKey,
      browserReason: reason,
      browserInitialUrl: initialUrl,
      browserHasDesktop: initialHasDesktop,
      browserComputerId: initialComputerId,
      ticketId: ticketId
    });
  }
}
