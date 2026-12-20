#!/usr/bin/env node
// Exporta fixtures de contrato desde GestionTM/packages/contracts para probar que la lógica
// replicada en Dart (apps/mobile/lib/domain) da exactamente los mismos resultados.
//
// Uso: node --experimental-transform-types tools/export-fixtures.mjs
// Env: CONTRACTS_SRC (por defecto ../GestionTM/packages/contracts/src)
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const src = resolve(here, process.env.CONTRACTS_SRC ?? '../../GestionTM/packages/contracts/src');
const out = resolve(here, '../contract_fixtures');
const load = (rel) => import(pathToFileURL(resolve(src, rel)).href);

const sm = await load('state-machines/work-order.ts');
const money = await load('estimates/money.ts');
const plate = await load('common/plate.ts');
const phone = await load('common/phone.ts');

mkdirSync(out, { recursive: true });
const write = (name, data) =>
  writeFileSync(resolve(out, name), JSON.stringify(data, null, 2) + '\n');

// --- Máquina de estados: todas las combinaciones from x to x flags ---
const transitions = [];
for (const from of sm.WORK_ORDER_STATUSES) {
  for (const to of sm.WORK_ORDER_STATUSES) {
    for (const approvalOverride of [false, true]) {
      for (const estimateApproved of [false, true]) {
        const d = sm.evaluateTransition(from, to, { approvalOverride, estimateApproved });
        transitions.push({
          from, to, approvalOverride, estimateApproved,
          result: d.ok
            ? { ok: true, approvalOverrideUsed: d.approvalOverrideUsed, approvedByEstimate: d.approvedByEstimate }
            : { ok: false, reason: d.reason, allowed: [...d.allowed] },
        });
      }
    }
  }
}
write('work_order_transitions.json', {
  statuses: [...sm.WORK_ORDER_STATUSES],
  transitions: Object.fromEntries(Object.entries(sm.WORK_ORDER_TRANSITIONS).map(([k, v]) => [k, [...v]])),
  publicLabels: sm.WORK_ORDER_STATUSES.flatMap((s) => [
    { status: s, showWaitingParts: false, label: sm.publicStatusLabel(s) },
    { status: s, showWaitingParts: true, label: sm.publicStatusLabel(s, { showWaitingParts: true }) },
  ]),
  evaluate: transitions,
});

// --- Dinero ---
const lineCases = [
  { quantity: 1, unitPrice: 100 },
  { quantity: 1.5, unitPrice: 333.33 },
  { quantity: 3, unitPrice: 0.01, taxRate: 0.1 },
  { quantity: 2, unitPrice: 1234.56, discountPct: 0.1, taxRate: 0.22 },
  { quantity: 0.33, unitPrice: 99.99, discountPct: 0.0725, taxRate: 0 },
  { quantity: 7, unitPrice: 0.05, discountPct: 0.5 },
  { quantity: 12.5, unitPrice: 1999.99, discountPct: 0.15, taxRate: 0.1 },
  { quantity: 99999.99, unitPrice: 99999999.99, taxRate: 0 },
  { quantity: 1, unitPrice: 0.15, taxRate: 0.1 },
  { quantity: 1, unitPrice: 0.05, taxRate: 0.1 },
  { quantity: 1, unitPrice: 1.005 },
  { quantity: 0, unitPrice: 10 },
  { quantity: 1, unitPrice: 10, discountPct: 1.5 },
  { quantity: 1, unitPrice: 10, taxRate: 0.21 },
  { quantity: 1.005, unitPrice: 10 },
  { quantity: 1, unitPrice: 100000000 },
];
const estimateCases = [
  [lineCases[1], lineCases[3], lineCases[6]],
  [lineCases[8], lineCases[9], lineCases[2]],
  [lineCases[0]],
  [],
  [lineCases[0], lineCases[11]],
];
const run = (fn) => {
  try {
    return { ok: true, value: fn() };
  } catch (e) {
    return { ok: false, code: e.code ?? 'UNKNOWN' };
  }
};
const lineOut = (l) => ({
  lineSubtotal: money.moneyString(l.lineSubtotal),
  lineTax: money.moneyString(l.lineTax),
  lineTotal: money.moneyString(l.lineTotal),
});
write('money.json', {
  lines: lineCases.map((input) => ({
    input,
    result: (() => {
      const r = run(() => lineOut(money.calculateLine(input)));
      return r.ok ? { ok: true, ...r.value } : r;
    })(),
  })),
  estimates: estimateCases.map((items) => ({
    items,
    result: (() => {
      const r = run(() => {
        const t = money.calculateEstimate(items);
        return {
          lines: t.lines.map(lineOut),
          subtotal: money.moneyString(t.subtotal),
          taxTotal: money.moneyString(t.taxTotal),
          total: money.moneyString(t.total),
        };
      });
      return r.ok ? { ok: true, ...r.value } : r;
    })(),
  })),
  format: [0, 0.5, 1, 1234.5, 1234567.5, 999999999999.99].flatMap((amount) =>
    ['UYU', 'USD'].map((currency) => ({ amount: money.moneyString(amount), currency, text: money.formatMoney(amount, currency) })),
  ),
});

// --- Matrícula ---
write('plate.json', [
  'saa-1234', 'SAA 1234', 'sbd.1357', 'ab', 'abc', 'ABCDEFGHIJ', 'ABCDEFGHIJK', 'ñandú1', '', ' a b c ',
].map((input) => {
  const normalized = plate.normalizePlate(input);
  return { input, normalized, valid: plate.isValidPlate(normalized) };
}));

// --- Teléfono ---
write('phone.json', [
  '+598 99 123 456', '00598 99 123 456', '598 99123456', '099 123 456', '99123456', '2 900 1234',
  '4 3322 1100', '(+598) 99 123 456', '12345678', '099 123 45', '+1 415 555 2671', '+34 612 345 678',
  'abc', '', '   ', '+', '++598 99123456', '598-99-123-456', '099.123.456', '0599123456', '+598 59 123 456',
].map((input) => ({ input, e164: phone.normalizePhoneE164(input) })));

console.log('Fixtures escritas en', out);
