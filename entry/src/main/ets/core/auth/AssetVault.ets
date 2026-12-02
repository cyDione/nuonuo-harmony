import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'AssetVault';
const ERR_ASSET_NOT_FOUND: number = 24000002;
const ERR_ASSET_ALREADY_EXISTS: number = 24000003;
const ALIAS_PREFIX: string = 'nuonuo_refresh_';

export interface VaultReadOutcome {
  status: string; // 'ok' | 'not_found' | 'transient_error'
  token: string;
  code: number;
}

function delayMs(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

export class AssetVault {
  private static encodeUtf8(value: string): Uint8Array {
    const encoder: util.TextEncoder = new util.TextEncoder();
    return encoder.encodeInto(value);
  }

  private static decodeUtf8(bytes: Uint8Array): string {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    return decoder.decodeToString(bytes, { stream: false });
  }

  private static buildAlias(serverId: string): Uint8Array {
    return AssetVault.encodeUtf8(`${ALIAS_PREFIX}${serverId}`);
  }

  /**
   * Persist refreshToken into HarmonyOS hardware-backed Asset Store without destroying
   * an existing valid secret on transient IPC/service errors.
   * Never logs secret plaintext.
   */
  public static async saveRefreshToken(serverId: string, refreshToken: string): Promise<void> {
    if (serverId.length === 0 || refreshToken.length === 0) {
      return;
    }
    const aliasBytes: Uint8Array = AssetVault.buildAlias(serverId);
    const secretBytes: Uint8Array = AssetVault.encodeUtf8(refreshToken);
    const labelBytes: Uint8Array = AssetVault.encodeUtf8('nuonuo_protocol_2');

    // 1. Prefer in-place atomic `asset.update` when an entry already exists for this serverId.
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, aliasBytes);
    const updates: asset.AssetMap = new Map();
    updates.set(asset.Tag.SECRET, secretBytes);
    updates.set(asset.Tag.DATA_LABEL_NORMAL_1, labelBytes);

    try {
      await asset.update(query, updates);
      return;
    } catch (updateErr) {
      const uErr: BusinessError = updateErr as BusinessError;
      if (uErr.code !== ERR_ASSET_NOT_FOUND) {
        hilog.warn(DOMAIN, TAG, 'Asset update warning (will try add overwrite). code=%{public}d', uErr.code);
      }
    }

    // 2. Entry does not exist yet (or attributes differed): add with DEVICE_FIRST_UNLOCKED + OVERWRITE.
    const attr: asset.AssetMap = new Map();
    attr.set(asset.Tag.ALIAS, aliasBytes);
    attr.set(asset.Tag.SECRET, secretBytes);
    attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    attr.set(asset.Tag.DATA_LABEL_NORMAL_1, labelBytes);

    try {
      await asset.add(attr);
      return;
    } catch (addErr) {
      const aErr: BusinessError = addErr as BusinessError;
      // Only remove + re-add when an older entry existed with incompatible immutable attributes (e.g. 24000003).
      if (aErr.code === ERR_ASSET_ALREADY_EXISTS) {
        try {
          await AssetVault.deleteRefreshToken(serverId);
          await asset.add(attr);
          return;
        } catch (replaceErr) {
          const rErr: BusinessError = replaceErr as BusinessError;
          hilog.error(DOMAIN, TAG, 'Asset replace failed for server. code=%{public}d', rErr.code);
          throw new Error(`AssetVault replace failed: ${rErr.code}`);
        }
      }
      // Retry once after brief IPC settle without deleting any existing token.
      await delayMs(120);
      try {
        await asset.add(attr);
      } catch (retryErr) {
        const err: BusinessError = retryErr as BusinessError;
        hilog.error(DOMAIN, TAG, 'Asset save failed for server. code=%{public}d', err.code);
        throw new Error(`AssetVault save failed: ${err.code}`);
      }
    }
  }

  public static async readRefreshTokenOutcome(serverId: string): Promise<VaultReadOutcome> {
    if (serverId.length === 0) {
      const emptyOut: VaultReadOutcome = { status: 'not_found', token: '', code: 0 };
      return emptyOut;
    }
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, AssetVault.buildAlias(serverId));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);

    for (let attempt: number = 0; attempt < 2; attempt++) {
      try {
        const rows: Array<asset.AssetMap> = await asset.query(query);
        if (!rows || rows.length === 0) {
          const emptyRows: VaultReadOutcome = { status: 'not_found', token: '', code: ERR_ASSET_NOT_FOUND };
          return emptyRows;
        }
        const secretBytes: Uint8Array = rows[0].get(asset.Tag.SECRET) as Uint8Array;
        if (!secretBytes || secretBytes.length === 0) {
          const emptySecret: VaultReadOutcome = { status: 'not_found', token: '', code: ERR_ASSET_NOT_FOUND };
          return emptySecret;
        }
        const okOut: VaultReadOutcome = {
          status: 'ok',
          token: AssetVault.decodeUtf8(secretBytes),
          code: 0
        };
        return okOut;
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        if (err.code === ERR_ASSET_NOT_FOUND) {
          hilog.info(DOMAIN, TAG, 'Asset not found (24000002)');
          const notFound: VaultReadOutcome = { status: 'not_found', token: '', code: ERR_ASSET_NOT_FOUND };
          return notFound;
        }
        hilog.warn(DOMAIN, TAG, 'Asset query transient error attempt=%{public}d code=%{public}d', attempt, err.code);
        if (attempt === 0) {
          await delayMs(180);
        } else {
          const transientOut: VaultReadOutcome = { status: 'transient_error', token: '', code: err.code };
          return transientOut;
        }
      }
    }
    const fallbackOut: VaultReadOutcome = { status: 'not_found', token: '', code: ERR_ASSET_NOT_FOUND };
    return fallbackOut;
  }

  public static async readRefreshToken(serverId: string): Promise<string | null> {
    const outcome: VaultReadOutcome = await AssetVault.readRefreshTokenOutcome(serverId);
    if (outcome.status === 'ok' && outcome.token.length > 0) {
      return outcome.token;
    }
    if (outcome.status === 'transient_error') {
      throw new Error(`AssetVault transient read error (${outcome.code})`);
    }
    return null;
  }

  public static async deleteRefreshToken(serverId: string): Promise<void> {
    if (serverId.length === 0) {
      return;
    }
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, AssetVault.buildAlias(serverId));

    try {
      await asset.remove(query);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      if (err.code !== ERR_ASSET_NOT_FOUND) {
        hilog.warn(DOMAIN, TAG, 'Asset delete failed. code=%{public}d', err.code);
      }
    }
  }
}
