import { describe, expect, it } from '@ohos/hypium';
import {
  BrowserHandoffResult,
  BrowserOpenResult,
  BrowsersOverview,
  OpenPageItem,
  TicketItem
} from '../../../main/ets/core/api/Models';
import { NuonuoApiError, NuonuoClient } from '../../../main/ets/core/api/NuonuoClient';
import { CompanionStore } from '../../../main/ets/core/store/CompanionStore';

interface DeferredOverview {
  resolve: (value: BrowsersOverview) => void;
  reject: (err: Error) => void;
}

function makePage(key: string, url: string, handoff: boolean): OpenPageItem {
  return {
    key: key,
    kind: key.startsWith('cloud:') ? 'cloud' : 'local',
    browser: key.startsWith('cloud:') ? 'desktop' : 'local',
    tab: key,
    title: 'Tab',
    url: url,
    handoff: handoff,
    hasDesktop: key.startsWith('cloud:')
  };
}

function makeOverview(pages: Array<OpenPageItem>): BrowsersOverview {
  return {
    available: true,
    computer: null,
    pages: pages
  };
}

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

class FakeBrowserClient extends NuonuoClient {
  public fetchDeferredQueue: Array<DeferredOverview> = [];
  public fetchCount: number = 0;
  public failNextReturn: boolean = false;
  public failNextFetch: boolean = false;
  public openResult: BrowserOpenResult = { key: 'local:tab_new', url: 'https://example.com', hasDesktop: false };
  public handoffResult: BrowserHandoffResult = {
    ok: true,
    key: 'local:tab_1',
    url: 'https://example.com',
    title: 'Example',
    hasDesktop: false
  };
  public returnCount: number = 0;

  public override async fetchBrowsers(): Promise<BrowsersOverview> {
    this.fetchCount += 1;
    if (this.failNextFetch) {
      this.failNextFetch = false;
      throw new NuonuoApiError(503, 'transient', 'list unavailable');
    }
    return await new Promise<BrowsersOverview>(
      (resolve: (value: BrowsersOverview) => void, reject: (err: Error) => void) => {
        this.fetchDeferredQueue.push({ resolve: resolve, reject: reject });
      }
    );
  }

  public override async openBrowserPage(_url?: string): Promise<BrowserOpenResult> {
    return this.openResult;
  }

  public override async handoffBrowserPage(_key: string): Promise<BrowserHandoffResult> {
    return this.handoffResult;
  }

  public override async returnBrowserPage(_key: string, _note?: string): Promise<void> {
    this.returnCount += 1;
    if (this.failNextReturn) {
      this.failNextReturn = false;
      throw new NuonuoApiError(500, 'return_failed', 'server rejected return');
    }
  }

  public override async fetchTickets(): Promise<Array<TicketItem>> {
    return [];
  }
}

export default function companionBrowserStoreTest(): void {
  describe('CompanionBrowserStore', () => {
    it('resolves open, handoff, and return immediately without awaiting slow GET /v1/browsers', 0, async () => {
      const client: FakeBrowserClient = new FakeBrowserClient();
      const store: CompanionStore = new CompanionStore(client);
      store.browsers = makeOverview([makePage('local:tab_1', 'https://a.test', false)]);

      // Even though GET /v1/browsers is unresolved (stalled), open/handoff/return must resolve immediately
      const opened: BrowserOpenResult = await store.openBrowserPage('https://example.com');
      expect(opened.key).assertEqual('local:tab_new');
      expect(store.browsers !== null && store.browsers.pages.length === 2).assertTrue();

      const handed: BrowserHandoffResult = await store.handoffBrowserPage('local:tab_1');
      expect(handed.ok).assertTrue();
      expect(store.browsers !== null && store.browsers.pages[0].handoff).assertTrue();

      await store.returnBrowserPage('local:tab_1');
      expect(client.returnCount).assertEqual(1);
      expect(store.browsers !== null && !store.browsers.pages[0].handoff).assertTrue();

      // Let scheduled background refresh run and resolve cleanly
      await sleep(20);
      expect(client.fetchCount >= 1).assertTrue();
      while (client.fetchDeferredQueue.length > 0) {
        const d: DeferredOverview | undefined = client.fetchDeferredQueue.shift();
        if (d !== undefined) {
          d.resolve(makeOverview([makePage('local:tab_1', 'https://example.com', false)]));
        }
      }
      store.clear();
    });

    it('drops stale GET /v1/browsers write-back that started before a newer handoff or return', 0, async () => {
      const client: FakeBrowserClient = new FakeBrowserClient();
      const store: CompanionStore = new CompanionStore(client);
      store.browsers = makeOverview([makePage('local:tab_1', 'https://a.test', false)]);

      // Start a slow GET /v1/browsers before handoff
      const slowGet: Promise<void> = store.refreshBrowsers();
      expect(client.fetchDeferredQueue.length).assertEqual(1);
      const staleReq: DeferredOverview = client.fetchDeferredQueue.shift() as DeferredOverview;

      // Handoff succeeds while slow GET is still in flight
      await store.handoffBrowserPage('local:tab_1');
      expect(store.browsers !== null && store.browsers.pages[0].handoff).assertTrue();

      // Slow GET finally resolves with stale handoff=false -> MUST be discarded
      staleReq.resolve(makeOverview([makePage('local:tab_1', 'https://a.test', false)]));
      await slowGet;
      expect(store.browsers !== null && store.browsers.pages[0].handoff).assertTrue();

      // Background refresh triggered by handoff brings authoritative handoff=true
      await sleep(20);
      while (client.fetchDeferredQueue.length > 0) {
        const d: DeferredOverview | undefined = client.fetchDeferredQueue.shift();
        if (d !== undefined) {
          d.resolve(makeOverview([makePage('local:tab_1', 'https://example.com', true)]));
        }
      }
      await sleep(10);
      expect(store.browsers !== null && store.browsers.pages[0].handoff).assertTrue();
      store.clear();
    });

    it('keeps POST receipt intact when background GET fails, and fails return when POST fails', 0, async () => {
      const client: FakeBrowserClient = new FakeBrowserClient();
      const store: CompanionStore = new CompanionStore(client);
      store.browsers = makeOverview([makePage('local:tab_1', 'https://a.test', false)]);

      // Background GET will throw 503 -> handoff POST must still succeed cleanly
      client.failNextFetch = true;
      const handed: BrowserHandoffResult = await store.handoffBrowserPage('local:tab_1');
      expect(handed.ok).assertTrue();
      await sleep(25);
      expect(store.browsers !== null && store.browsers.pages[0].handoff).assertTrue();

      // Return POST failure MUST reject and MUST NOT fake handoff=false
      client.failNextReturn = true;
      let rejected: boolean = false;
      try {
        await store.returnBrowserPage('local:tab_1');
      } catch (err) {
        rejected = true;
      }
      expect(rejected).assertTrue();
      expect(store.browsers !== null && store.browsers.pages[0].handoff).assertTrue();
      store.clear();
    });

    it('keeps a previous server handoff receipt out of a newly paired page with the same key', 0, async () => {
      const client: FakeBrowserClient = new FakeBrowserClient();
      const store: CompanionStore = new CompanionStore(client);
      const pending: Promise<BrowserHandoffResult> = store.handoffBrowserPage('local:tab_1');
      store.clear();
      store.browsers = makeOverview([makePage('local:tab_1', 'https://new.test', false)]);
      let rejected: boolean = false;
      try {
        await pending;
      } catch (err) {
        rejected = true;
      }
      expect(rejected).assertTrue();
      expect(store.browsers.pages[0].url).assertEqual('https://new.test');
      expect(store.browsers.pages[0].handoff).assertFalse();
      await sleep(20);
      expect(client.fetchCount).assertEqual(0);
      store.clear();
    });

    it('preserves the cloud browser and tab names in the cache before the overview arrives', 0, async () => {
      const client: FakeBrowserClient = new FakeBrowserClient();
      client.openResult = { key: 'cloud:box:work:tab_2', hasDesktop: false };
      const store: CompanionStore = new CompanionStore(client);
      store.browsers = makeOverview([]);
      await store.openBrowserPage();
      const page: OpenPageItem = store.browsers.pages[0];
      expect(page.computerId).assertEqual('box');
      expect(page.browser).assertEqual('work');
      expect(page.tab).assertEqual('tab_2');
      expect(page.hasDesktop).assertFalse();
      store.clear();
    });

    it('drops in-flight GET /v1/browsers results after store.clear()', 0, async () => {
      const client: FakeBrowserClient = new FakeBrowserClient();
      const store: CompanionStore = new CompanionStore(client);

      const pendingGet: Promise<void> = store.refreshBrowsers();
      expect(client.fetchDeferredQueue.length).assertEqual(1);
      const req: DeferredOverview = client.fetchDeferredQueue.shift() as DeferredOverview;

      store.clear();
      req.resolve(makeOverview([makePage('local:stale', 'https://old.server', false)]));
      await pendingGet;
      expect(store.browsers).assertNull();
    });
  });
}
