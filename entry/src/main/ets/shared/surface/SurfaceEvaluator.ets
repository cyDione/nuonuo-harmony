import { NuonuoSurface, SurfaceComponentNode } from '../../core/api/Models';

export type SurfaceDataMap = Record<string, Object | null>;

const UNSAFE_KEYS: Array<string> = ['__proto__', 'constructor', 'prototype'];
const SAFE_SEGMENT_RE: RegExp = /^[a-zA-Z0-9_-]{1,40}$/;
const NUMERIC_LITERAL_RE: RegExp = /^-?\d+(\.\d+)?$/;
const DATE_ONLY_RE: RegExp = /^\d{4}-\d{2}-\d{2}$/;
const ISO_DATETIME_RE: RegExp = /^\d{4}-\d{2}-\d{2}T/;
const FN_CALL_RE: RegExp = /^([a-zA-Z]+)\(([\s\S]*)\)$/;
const WEEK_NAMES: Array<string> = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

export interface FormattedCardTitle {
  text: string;
  isDate: boolean;
}

function isUnsafeKey(key: string): boolean {
  return UNSAFE_KEYS.indexOf(key) >= 0;
}

function cloneSafeMap(obj: Object | null | undefined): SurfaceDataMap {
  const out: SurfaceDataMap = {};
  if (obj === null || obj === undefined || typeof obj !== 'object' || Array.isArray(obj)) {
    return out;
  }
  const src: SurfaceDataMap = obj as SurfaceDataMap;
  const keys: Array<string> = Object.keys(src);
  for (let i: number = 0; i < keys.length; i++) {
    const k: string = keys[i];
    if (!isUnsafeKey(k)) {
      out[k] = src[k];
    }
  }
  return out;
}

export function cloneSurfaceDataModel(dataModel: SurfaceDataMap | null | undefined): SurfaceDataMap {
  return cloneSafeMap(dataModel);
}

export function normalizeBindPath(bind: string): Array<string> {
  const trimmed: string = bind.trim();
  if (!trimmed.startsWith('@')) {
    return [];
  }
  let body: string = trimmed.substring(1);
  while (body.startsWith('/')) {
    body = body.substring(1);
  }
  if (body.length === 0) {
    return [];
  }
  const rawParts: Array<string> = body.split(/[./]/);
  const parts: Array<string> = [];
  for (let i: number = 0; i < rawParts.length; i++) {
    const seg: string = rawParts[i].trim();
    if (seg.length === 0) {
      continue;
    }
    if (isUnsafeKey(seg) || !SAFE_SEGMENT_RE.test(seg)) {
      return [];
    }
    parts.push(seg);
  }
  return parts;
}

export function getSurfaceValue(
  dataModel: SurfaceDataMap,
  bind: string
): Object | null | undefined {
  const parts: Array<string> = normalizeBindPath(bind);
  if (parts.length === 0) {
    return undefined;
  }
  let cur: Object | null | undefined = dataModel;
  for (let i: number = 0; i < parts.length; i++) {
    if (cur === null || cur === undefined || typeof cur !== 'object' || Array.isArray(cur)) {
      return undefined;
    }
    const rec: SurfaceDataMap = cur as SurfaceDataMap;
    const key: string = parts[i];
    if (isUnsafeKey(key) || Object.keys(rec).indexOf(key) < 0) {
      return undefined;
    }
    cur = rec[key];
  }
  return cur;
}

export function setSurfaceValue(
  dataModel: SurfaceDataMap,
  bind: string,
  value: Object | null
): SurfaceDataMap {
  const parts: Array<string> = normalizeBindPath(bind);
  if (parts.length === 0) {
    return dataModel;
  }
  const root: SurfaceDataMap = cloneSafeMap(dataModel);
  let cur: SurfaceDataMap = root;
  for (let i: number = 0; i < parts.length - 1; i++) {
    const seg: string = parts[i];
    const existing: Object | null | undefined = Object.keys(cur).indexOf(seg) >= 0 ? cur[seg] : undefined;
    const next: SurfaceDataMap = cloneSafeMap(existing);
    cur[seg] = next;
    cur = next;
  }
  cur[parts[parts.length - 1]] = value;
  return root;
}

function splitArgs(raw: string): Array<string> {
  const args: Array<string> = [];
  let depth: number = 0;
  let quote: string = '';
  let cur: string = '';
  for (let i: number = 0; i < raw.length; i++) {
    const ch: string = raw.charAt(i);
    if (quote.length > 0) {
      cur += ch;
      if (ch === quote && (i === 0 || raw.charAt(i - 1) !== '\\')) {
        quote = '';
      }
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      cur += ch;
      continue;
    }
    if (ch === '(') {
      depth += 1;
      cur += ch;
      continue;
    }
    if (ch === ')') {
      depth = Math.max(0, depth - 1);
      cur += ch;
      continue;
    }
    if (ch === ',' && depth === 0) {
      args.push(cur.trim());
      cur = '';
      continue;
    }
    cur += ch;
  }
  if (cur.trim().length > 0) {
    args.push(cur.trim());
  }
  return args;
}

function unquoteArg(raw: string): string {
  const t: string = raw.trim();
  if ((t.startsWith("'") && t.endsWith("'")) || (t.startsWith('"') && t.endsWith('"'))) {
    return t.substring(1, t.length - 1);
  }
  return t;
}

function toFiniteNumber(val: Object | null | undefined): number {
  if (typeof val === 'number') {
    return Number.isFinite(val) ? val : 0;
  }
  if (typeof val === 'string') {
    const n: number = Number(val);
    return Number.isFinite(n) ? n : 0;
  }
  return 0;
}

export function formatThousands(num: number): string {
  const rounded: number = Math.round(num * 100) / 100;
  const isNeg: boolean = rounded < 0;
  const absVal: number = Math.abs(rounded);
  const str: string = Number.isInteger(absVal) ? `${absVal}` : `${absVal}`;
  const dotIdx: number = str.indexOf('.');
  const intPart: string = dotIdx >= 0 ? str.substring(0, dotIdx) : str;
  const fracPart: string = dotIdx >= 0 ? str.substring(dotIdx) : '';

  let grouped: string = '';
  let count: number = 0;
  for (let i: number = intPart.length - 1; i >= 0; i--) {
    if (count > 0 && count % 3 === 0) {
      grouped = `,${grouped}`;
    }
    grouped = `${intPart.charAt(i)}${grouped}`;
    count += 1;
  }
  return `${isNeg ? '-' : ''}${grouped}${fracPart}`;
}

function stringifySurfaceValue(val: Object | null | undefined): string {
  if (val === undefined || val === null) {
    return '';
  }
  if (Array.isArray(val)) {
    const arr: Array<Object | null> = val as Array<Object | null>;
    const parts: Array<string> = [];
    for (let i: number = 0; i < arr.length; i++) {
      parts.push(String(arr[i] ?? ''));
    }
    return parts.join(', ');
  }
  return String(val);
}

/**
 * Deterministic zero-eval expression evaluator for Nuonuo Surface v1.
 * Strictly supports: @path, numeric/string literals, and 4 pure functions:
 * count, sum (1-arg or 3-arg filtered), daysBetween, currency.
 */
export function evaluateSurfaceExpr(
  expr: string,
  dataModel: SurfaceDataMap
): Object | null | undefined {
  const t: string = expr.trim();
  if (t.length === 0) {
    return '';
  }
  if (t.startsWith('@')) {
    return getSurfaceValue(dataModel, t);
  }
  if (NUMERIC_LITERAL_RE.test(t)) {
    return Number(t);
  }
  if ((t.startsWith("'") && t.endsWith("'")) || (t.startsWith('"') && t.endsWith('"'))) {
    return unquoteArg(t);
  }

  const fnMatch: RegExpExecArray | null = FN_CALL_RE.exec(t);
  if (fnMatch === null) {
    return t;
  }
  const fnName: string = fnMatch[1];
  const rawArgs: string = fnMatch[2] ?? '';
  const args: Array<string> = splitArgs(rawArgs);

  if (fnName === 'count') {
    const val: Object | null | undefined = args.length > 0 ? evaluateSurfaceExpr(args[0], dataModel) : undefined;
    if (Array.isArray(val)) {
      return (val as Array<Object | null>).length;
    }
    if (typeof val === 'string') {
      return val.trim().length > 0 ? 1 : 0;
    }
    if (typeof val === 'boolean') {
      return val ? 1 : 0;
    }
    if (typeof val === 'number') {
      return val !== 0 ? 1 : 0;
    }
    return val !== undefined && val !== null ? 1 : 0;
  }

  if (fnName === 'sum') {
    if (args.length === 1) {
      const val: Object | null | undefined = evaluateSurfaceExpr(args[0], dataModel);
      if (Array.isArray(val)) {
        const arr: Array<Object | null> = val as Array<Object | null>;
        let acc: number = 0;
        for (let i: number = 0; i < arr.length; i++) {
          acc += toFiniteNumber(arr[i]);
        }
        return Math.round(acc * 100) / 100;
      }
      return Math.round(toFiniteNumber(val) * 100) / 100;
    }
    const itemsVal: Object | null | undefined = args.length > 0 ? evaluateSurfaceExpr(args[0], dataModel) : [];
    const selectedVal: Object | null | undefined = args.length > 1 ? evaluateSurfaceExpr(args[1], dataModel) : undefined;
    const fieldName: string = args.length > 2 ? unquoteArg(args[2]) : 'price';
    if (!Array.isArray(itemsVal) || isUnsafeKey(fieldName)) {
      return 0;
    }
    const selectedKeys: Array<string> | null = buildSelectedKeyFilter(selectedVal);
    const itemsArr: Array<Object | null> = itemsVal as Array<Object | null>;
    let total: number = 0;
    for (let i: number = 0; i < itemsArr.length; i++) {
      const row: Object | null = itemsArr[i];
      if (row === null || row === undefined || typeof row !== 'object' || Array.isArray(row)) {
        continue;
      }
      const rec: SurfaceDataMap = row as SurfaceDataMap;
      const keys: Array<string> = Object.keys(rec);
      const rawKey: Object | null | undefined = keys.indexOf('value') >= 0
        ? rec['value']
        : (keys.indexOf('id') >= 0 ? rec['id'] : '');
      const keyStr: string = String(rawKey ?? '');
      if (selectedKeys !== null && selectedKeys.indexOf(keyStr) < 0) {
        continue;
      }
      if (keys.indexOf(fieldName) >= 0) {
        total += toFiniteNumber(rec[fieldName]);
      }
    }
    return Math.round(total * 100) / 100;
  }

  if (fnName === 'daysBetween') {
    const rawA: string = stringifySurfaceValue(args.length > 0 ? evaluateSurfaceExpr(args[0], dataModel) : '').slice(0, 10);
    const rawB: string = stringifySurfaceValue(args.length > 1 ? evaluateSurfaceExpr(args[1], dataModel) : '').slice(0, 10);
    const startMs: number = Date.parse(`${rawA}T00:00:00Z`);
    const endMs: number = Date.parse(`${rawB}T00:00:00Z`);
    if (Number.isNaN(startMs) || Number.isNaN(endMs)) {
      return 0;
    }
    return Math.max(0, Math.round((endMs - startMs) / 86400000));
  }

  if (fnName === 'currency') {
    const rawNum: Object | null | undefined = args.length > 0 ? evaluateSurfaceExpr(args[0], dataModel) : 0;
    const symbol: string = args.length > 1 ? unquoteArg(args[1]) : '¥';
    const num: number = toFiniteNumber(rawNum);
    return `${symbol}${formatThousands(num)}`;
  }

  return '';
}

function buildSelectedKeyFilter(selectedVal: Object | null | undefined): Array<string> | null {
  if (Array.isArray(selectedVal)) {
    const arr: Array<Object | null> = selectedVal as Array<Object | null>;
    const out: Array<string> = [];
    for (let i: number = 0; i < arr.length; i++) {
      out.push(String(arr[i] ?? ''));
    }
    return out;
  }
  if (selectedVal !== undefined && selectedVal !== null && String(selectedVal).length > 0) {
    return [String(selectedVal)];
  }
  return null;
}

export function evaluateSurfaceText(template: string, dataModel: SurfaceDataMap): string {
  if (!template || (template.indexOf('${') < 0 && template.indexOf('@{') < 0)) {
    return template;
  }
  const afterExpr: string = template.replace(/\$\{([^}]{1,160})\}/g, (_match: string, expr: string): string => {
    const val: Object | null | undefined = evaluateSurfaceExpr(expr, dataModel);
    return stringifySurfaceValue(val);
  });
  return afterExpr.replace(/@\{([^}]{1,80})\}/g, (_match: string, path: string): string => {
    const normalized: string = path.startsWith('@') ? path : `@${path}`;
    const val: Object | null | undefined = getSurfaceValue(dataModel, normalized);
    return stringifySurfaceValue(val);
  });
}

export function formatSurfaceCardTitle(rawTitle: string): FormattedCardTitle {
  if (!DATE_ONLY_RE.test(rawTitle)) {
    return { text: rawTitle, isDate: false };
  }
  const parts: Array<string> = rawTitle.split('-');
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const day: number = Number(parts[2]);
  const target: Date = new Date(year, month - 1, day, 0, 0, 0, 0);
  if (Number.isNaN(target.getTime())) {
    return { text: rawTitle, isDate: false };
  }
  const now: Date = new Date();
  const todayStart: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, 0, 0, 0);
  const diffDays: number = Math.round((target.getTime() - todayStart.getTime()) / 86400000);
  let rel: string = '';
  if (diffDays === 0) rel = '今天 · ';
  else if (diffDays === 1) rel = '明天 · ';
  else if (diffDays === 2) rel = '后天 · ';
  else if (diffDays === -1) rel = '昨天 · ';
  return {
    text: `${rel}${month} 月 ${day} 日 ${WEEK_NAMES[target.getDay()]}`,
    isDate: true
  };
}

export function formatSurfaceTimelineSlot(time: string, end?: string): string {
  if (ISO_DATETIME_RE.test(time)) {
    const d: Date = new Date(time);
    if (!Number.isNaN(d.getTime())) {
      const m: number = d.getMonth() + 1;
      const day: number = d.getDate();
      const hh: string = String(d.getHours()).padStart(2, '0');
      const mm: string = String(d.getMinutes()).padStart(2, '0');
      return `${m}/${day} ${hh}:${mm}`;
    }
  }
  return end && end.length > 0 ? `${time} – ${end}` : time;
}

export function summarizeSurfaceForList(surface: NuonuoSurface): string {
  let root: SurfaceComponentNode | null = null;
  for (let i: number = 0; i < surface.components.length; i++) {
    if (surface.components[i].id === surface.root) {
      root = surface.components[i];
      break;
    }
  }
  if (root === null) {
    return '待你确认一张交互卡片';
  }
  const model: SurfaceDataMap = surface.status === 'submitted' && surface.resolution && surface.resolution.values
    ? surface.resolution.values
    : (surface.dataModel ?? {});
  const title: string = evaluateSurfaceText(root.title ?? '', model);
  if (surface.status === 'submitted' && surface.resolution) {
    return `${title} · ✓ ${surface.resolution.summary || surface.resolution.label}`;
  }
  const badge: string = root.badge ? evaluateSurfaceText(root.badge, model) : '';
  return badge.length > 0 ? `${title} · ${badge}` : title;
}
