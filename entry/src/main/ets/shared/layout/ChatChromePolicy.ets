/**
 * Pure, zero-UI-dependency policy rules for Chat chrome, composer actions, and single-Mochi placement.
 * Shared directly by NuonuoShell, NuonuoDockViews, MochiNodeBridge, ChatComposerBar, and Hypium tests.
 */

export type ChatComposerRightAction = 'mic' | 'send';

export interface ChatComposerActionState {
  rightAction: ChatComposerRightAction;
  showStop: boolean;
  showVoiceOverlay: boolean;
  showMochiInComposer: boolean;
}

export type MochiSlotKey =
  'title_chat_folded'
  | 'title_chat_unfolded'
  | 'dock_orb'
  | 'dock_task'
  | 'dock_idle'
  | 'dock_approval'
  | 'dock_tts'
  | 'flight'
  | 'companion';

// Standard HDS MINI titleBar height (Feed / Plan / Companion tabs & top action row alignment baseline).
export const STANDARD_TITLE_BAR_HEIGHT_VP: number = 56;

// Measured API 26 native HdsNavigation titleBar circular menu/close button outer diameter & edge margin.
// Shared across CompanionSheet's left Mochi circle, center TabSegmentButtonV2 track height, and right
// native close reserve so all three header controls align on one 40vp visual rhythm with mirrored 16vp margins.
export const NATIVE_TITLE_BAR_ACTION_SIZE_VP: number = 40;
export const COMPANION_EDGE_PADDING_VP: number = 16;

// 1.3x enlarged official Mochi figure (52x38 -> 67.6x49.4vp, preserving 36:26 viewBox) centered inside
// a 72.8x72.8vp native HDS circular material button (56 * 1.3), with assistant name tucked directly beneath,
// hosted inside native HdsNavigationTitleMode.FULL (112vp) titleBar without overflow or clipping.
export const CHAT_HEADER_MOCHI_WIDTH_VP: number = 67.6;
export const CHAT_HEADER_MOCHI_HEIGHT_VP: number = 49.4;
export const CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP: number = 72.8;
export const CHAT_HEADER_TOP_PADDING_VP: number = 4;
export const CHAT_HEADER_NAME_GAP_VP: number = 3;
export const CHAT_HEADER_NAME_FONT_SIZE_VP: number = 12;
export const CHAT_HEADER_NAME_BASE_LINE_HEIGHT_FP: number = 15;
export const CHAT_HEADER_NAME_MAX_FONT_SCALE: number = 1.25;
export const CHAT_HEADER_HERO_HEIGHT_VP: number = 99;
export const CHAT_TITLE_BAR_HEIGHT_VP: number = 112;
export const CHAT_TOP_CONTENT_BASE_PADDING_VP: number = 124;
export const CHAT_VOICE_HOLD_THRESHOLD_MS: number = 220;

// Shared Mochi carrier sizes across CompanionSheet (36x36 square inside 40vp native-matched circle)
// and non-chat HdsTabs.miniBar. Chat (72.8vp) and Companion (40vp) use two separate outer circles.
export const COMPANION_MOCHI_SLOT_SIZE_VP: number = 36;
export const COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP: number = NATIVE_TITLE_BAR_ACTION_SIZE_VP;
export const DOCK_ORB_MOCHI_SLOT_SIZE_VP: number = 38;
export const DOCK_BANNER_MOCHI_SLOT_SIZE_VP: number = 34;
export const DOCK_IDLE_MOCHI_SLOT_SIZE_VP: number = 32;

/**
 * Computes the effective rendered vp height of the single-line assistant name beneath the Chat top
 * circular Mochi button under a given accessibility fontScale (for vertical budget checks only).
 * NOTE: Text.lineHeight() in ArkUI interprets numeric values in fp and applies fontScale (clamped
 * by maxFontScale) automatically; always pass the unscaled CHAT_HEADER_NAME_BASE_LINE_HEIGHT_FP
 * (15fp) to Text.lineHeight() to avoid double-multiplying under WithEnv / large system font scales.
 */
export function resolveChatHeaderLabelLineHeight(fontScale: number): number {
  const effectiveScale: number = Number.isFinite(fontScale)
    ? Math.max(1.0, Math.min(CHAT_HEADER_NAME_MAX_FONT_SCALE, fontScale))
    : 1.0;
  return Math.ceil(CHAT_HEADER_NAME_BASE_LINE_HEIGHT_FP * effectiveScale);
}

/**
 * Computes total vertical span of the Chat top header hero (top pad + 72.8vp circle + tight gap + name line).
 */
export function resolveChatHeaderHeroTotalHeight(fontScale: number): number {
  return CHAT_HEADER_TOP_PADDING_VP +
    CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP +
    CHAT_HEADER_NAME_GAP_VP +
    resolveChatHeaderLabelLineHeight(fontScale);
}

/**
 * Resolves the deterministic right-slot action & stop/recording states for both Main Chat (HdsTabs miniBar)
 * and Side Chat (ChatComposerBar).
 * - Empty draft with no attachments -> explicit Mic voice button ('mic').
 * - Any non-whitespace draft text or >= 1 pending attachment (when not uploading/sending) -> Send ('send').
 * - Generating/running conversation with empty draft & not recording -> Stop button visible alongside Mic.
 * - Mochi mascot NEVER renders inside the chat input area (including during recording).
 */
export function resolveChatComposerActionState(
  draftText: string,
  pendingAttachmentCount: number,
  uploading: boolean,
  sendingMessage: boolean,
  voiceRecording: boolean,
  conversationBusy: boolean
): ChatComposerActionState {
  const hasPayload: boolean = draftText.trim().length > 0 || pendingAttachmentCount > 0;
  const canSend: boolean = hasPayload && !uploading && !sendingMessage;
  return {
    rightAction: canSend ? 'send' : 'mic',
    showStop: !canSend && !voiceRecording && conversationBusy,
    showVoiceOverlay: voiceRecording,
    showMochiInComposer: false
  };
}

/**
 * Returns whether the given slot hosts Mochi in the Chat top header rather than the bottom HdsTabs miniBar.
 */
export function isChatTitleMochiSlot(slot: MochiSlotKey): boolean {
  return slot === 'title_chat_folded' || slot === 'title_chat_unfolded';
}

/**
 * On the Chat tab (index 0), Mochi lives exclusively in the centered top header so the bottom HdsTabs
 * miniBar never duplicates the same mascot. Feed (1) and Plan (2) host Mochi inside the native HDS miniBar.
 */
export function shouldShowMochiInMiniBar(targetTabIndex: number): boolean {
  return targetTabIndex !== 0;
}

/**
 * Deterministically resolves the single active Mochi host slot across tabs, fold states, and miniBar modes.
 */
export function resolveExpectedMochiSlot(
  targetTabIndex: number,
  miniBarExpanded: boolean,
  miniBarMode: string,
  voiceRecording: boolean,
  isUnfolded: boolean,
  hasRunningTicket: boolean
): MochiSlotKey {
  if (targetTabIndex === 0) {
    return isUnfolded ? 'title_chat_unfolded' : 'title_chat_folded';
  }
  if (miniBarMode === 'tts') {
    return 'dock_tts';
  }
  if (miniBarMode === 'approval') {
    return 'dock_approval';
  }
  if (miniBarExpanded) {
    if (hasRunningTicket) {
      return 'dock_task';
    }
    if (!isUnfolded || (miniBarMode !== 'idle' && !voiceRecording)) {
      return 'dock_idle';
    }
  }
  return 'dock_orb';
}

/**
 * Computes safe horizontal max width for the centered Chat header hero so it never collides with
 * the left thread switcher (or sidebar divider) and right native HDS Settings menu button.
 */
export function resolveChatHeaderHeroMaxWidth(windowWidthVp: number, isUnfolded: boolean, sideBarWidthVp: number): number {
  if (isUnfolded) {
    const rightPaneW: number = Math.max(240, windowWidthVp - Math.max(200, sideBarWidthVp));
    return Math.max(100, Math.min(240, Math.floor(rightPaneW - 144)));
  }
  return Math.max(100, Math.min(220, Math.floor(windowWidthVp - 136)));
}
