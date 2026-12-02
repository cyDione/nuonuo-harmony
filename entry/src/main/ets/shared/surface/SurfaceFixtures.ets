import { NuonuoSurface } from '../../core/api/Models';

/**
 * Official Section 5.5 Standard JSON Test Fixtures for Nuonuo Surface v1 (A2UI v1.0).
 * Used exclusively for ArkUI @Preview and Hypium unit tests — NEVER loaded into production stores.
 */

export const FIXTURE_A_SUBSCRIPTION_AUDIT_JSON: string = `{
  "version": "1.0",
  "surfaceId": "srf_demo_sub_audit",
  "catalogId": "https://nuonuo.ai/catalogs/core/v1/catalog.json",
  "root": "root",
  "interactive": true,
  "status": "pending",
  "dataModel": {
    "selected": ["cloud_a", "board_b"],
    "sendCopy": true,
    "items": [
      { "value": "cloud_a", "price": 820 },
      { "value": "board_b", "price": 600 },
      { "value": "music_c", "price": 198 }
    ]
  },
  "components": [
    {
      "id": "root",
      "component": "Card",
      "title": "闲置订阅清查",
      "subtitle": "勾选需要帮你草拟退订邮件的服务",
      "badge": "省 \${currency(sum(@items, @selected, 'price'), '¥')}/年",
      "tone": "accent",
      "children": ["choices", "copy_toggle", "actions"]
    },
    {
      "id": "choices",
      "component": "ChoiceGroup",
      "bind": "@selected",
      "label": "发现 3 项低频自动续费",
      "multiple": true,
      "variant": "list",
      "options": [
        { "value": "cloud_a", "label": "测试云主机实例", "description": "近 60 天零公网流量", "meta": "¥820/年", "price": 820 },
        { "value": "board_b", "label": "旧团队白板 Pro", "description": "上次打开是 4 个月前", "meta": "¥600/年", "price": 600 },
        { "value": "music_c", "label": "独立播客会员", "description": "近 30 天播放 1 次", "meta": "¥198/年", "price": 198 }
      ]
    },
    {
      "id": "copy_toggle",
      "component": "ToggleRow",
      "bind": "@sendCopy",
      "label": "退订草稿同步抄送我的主邮箱"
    },
    {
      "id": "actions",
      "component": "ActionBar",
      "actions": [
        { "id": "confirm", "label": "草拟退订（\${count(@selected)} 项）", "style": "primary" },
        { "id": "skip", "label": "暂不处理", "style": "secondary" }
      ]
    }
  ]
}`;

export const FIXTURE_B_SCHEDULE_PLACE_JSON: string = `{
  "version": "1.0",
  "surfaceId": "srf_demo_kyoto_day1",
  "catalogId": "https://nuonuo.ai/catalogs/core/v1/catalog.json",
  "root": "root",
  "interactive": false,
  "dataModel": {},
  "components": [
    {
      "id": "root",
      "component": "Card",
      "title": "2026-11-28",
      "badge": "3 件",
      "children": ["schedule", "div1", "venue"]
    },
    {
      "id": "schedule",
      "component": "Timeline",
      "items": [
        { "time": "09:30", "end": "11:30", "title": "南禅寺水路阁漫步", "subtitle": "左京区南禅寺福地町", "highlight": true },
        { "time": "12:15", "end": "13:30", "title": "顺正汤豆腐午餐", "subtitle": "已备注靠庭院窗位" },
        { "time": "14:30", "title": "哲学之道至银阁寺", "subtitle": "步行约 1.8 km" }
      ]
    },
    { "id": "div1", "component": "Divider" },
    {
      "id": "venue",
      "component": "PlaceItem",
      "name": "南禅寺 顺正",
      "address": "京都市左京区南禅寺草川町 60",
      "note": "距蹴上站步行 6 分钟"
    }
  ]
}`;

export function loadFixtureASubscriptionAudit(): NuonuoSurface {
  return JSON.parse(FIXTURE_A_SUBSCRIPTION_AUDIT_JSON) as NuonuoSurface;
}

export function loadFixtureBSchedulePlace(): NuonuoSurface {
  return JSON.parse(FIXTURE_B_SCHEDULE_PLACE_JSON) as NuonuoSurface;
}
