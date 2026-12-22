import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { AVERAGE_SPEEDS_DOWWISE_ENDPOINT } from '../../constants';
import { ENV_CONFIG } from '../../support/env';
import { resolveTestData } from '../../support/testData';
import { CustomWorld } from '../../support/world';

// rowsHash() can't hold duplicate keys, so an array param (key ending in "[]") takes a
// comma-separated value that is sent as one query param per value.
function buildQuery(params: Record<string, string>): string {
  return Object.entries(params)
    .flatMap(([key, value]) => (key.endsWith('[]') ? value.split(',') : [value]).map((v) => `${key}=${encodeURIComponent(resolveTestData(v.trim()))}`))
    .join('&');
}

function authHeaders(world: CustomWorld): Record<string, string> {
  return {
    Accept: 'application/json',
    'X-FEClient-Key': ENV_CONFIG.feClientKey,
    ...(world.customerApiKey ? { 'X-Customer-API-Key': world.customerApiKey } : {})
  };
}

const VALID_QUERY_PARAMS: Record<string, string> = {
  sid: 'site-247',
  'timestamp[start]': '{{START}}Z',
  'timestamp[end]': '{{END}}Z',
  time_interval: '60'
};

const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

// The backend converts with 1.60934 rather than the exact 1.609344 km per mile, so the mph check
// uses a relative tolerance; sums of floats use an absolute one.
const KPH_PER_MPH = 1.609344;
const RELATIVE_TOLERANCE = 1e-5;
const TOLERANCE = 1e-6;

interface DowSpeedEntry {
  group_key?: string;
  group_value?: { dow?: number; dayOfTheWeek?: string; tIdx?: number };
  aggregation_type?: string;
  aggregation_value?: number | null;
  aggregation_field?: string;
  samples?: number;
}

interface DowSpeedBody {
  data?: DowSpeedEntry[];
  meta?: {
    total_groups?: number;
    total_samples?: number;
    grouping?: { time_interval?: number; slots_per_day?: number; days?: number; timezone?: string; speed_unit?: string; zone_kind?: string; zone_ids?: number[] };
  };
}

// Movementwise rows, used for the cross-checks against /average_speeds/movementwise.
interface SlotEntry {
  group_value?: { tIdx?: number };
  aggregation_value?: number | null;
  samples?: number;
}

async function dowSpeeds(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${AVERAGE_SPEEDS_DOWWISE_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

async function body(world: CustomWorld): Promise<DowSpeedBody> {
  return (await world.response?.json()) as DowSpeedBody;
}

async function entries(world: CustomWorld): Promise<DowSpeedEntry[]> {
  const data = (await body(world)).data;
  assert.ok(Array.isArray(data) && data.length > 0, 'expected "data" to be a non-empty array');
  return data;
}

function remembered(world: CustomWorld): DowSpeedBody {
  const stored = world.storedResponses.dowAverageSpeeds as DowSpeedBody | undefined;
  assert.ok(stored, 'expected day-of-week average speeds to have been remembered');
  return stored;
}

const key = (dow: number, tIdx: number) => `${dow}/${tIdx}`;
const entryKey = (entry: DowSpeedEntry) => key(entry.group_value!.dow!, entry.group_value!.tIdx!);
const close = (actual: number, expected: number) => Math.abs(actual - expected) < TOLERANCE;

function weightedMean(rows: { aggregation_value?: number | null; samples?: number }[]): { value: number | null; samples: number } {
  const samples = rows.reduce((sum, r) => sum + (r.samples ?? 0), 0);
  if (samples === 0) return { value: null, samples };
  return { value: rows.reduce((sum, r) => sum + (r.aggregation_value ?? 0) * (r.samples ?? 0), 0) / samples, samples };
}

When('I request average speeds by day of week with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await dowSpeeds(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request average speeds by day of week without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await dowSpeeds(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request average speeds by day of week without the X-FEClient-Key header', async function (this: CustomWorld) {
  await dowSpeeds(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the average speeds by day of week', async function (this: CustomWorld) {
  this.storedResponses.dowAverageSpeeds = await body(this);
});

// Always all 7 days x slots_per_day, in day then slot order; days without data are null slots.
Then('the response body should contain a complete day-of-week speed grid with {int} slots per day', async function (this: CustomWorld, slots: number) {
  const { meta } = await body(this);
  const data = await entries(this);
  assert.equal(meta?.grouping?.slots_per_day, slots);
  assert.equal(meta?.grouping?.time_interval, 1440 / slots);
  assert.equal(meta?.grouping?.days, 7);
  assert.equal(meta?.grouping?.zone_kind, 'vehicle');
  assert.equal(data.length, 7 * slots, `expected 7 days x ${slots} slots`);
  assert.equal(meta?.total_groups, data.length, 'expected meta.total_groups to equal the number of rows');
  let samples = 0;
  data.forEach((entry, i) => {
    const label = JSON.stringify(entry);
    assert.deepEqual(Object.keys(entry).sort(), ['aggregation_field', 'aggregation_type', 'aggregation_value', 'group_key', 'group_value', 'samples'], label);
    assert.equal(entry.group_key, 'dow_wise', label);
    assert.equal(entry.aggregation_type, 'average', label);
    assert.equal(entry.aggregation_field, 'avg_speed', label);
    assert.deepEqual(Object.keys(entry.group_value ?? {}).sort(), ['dayOfTheWeek', 'dow', 'tIdx'], label);
    assert.equal(entry.group_value!.dow, Math.floor(i / slots), `row ${i} out of order: ${label}`);
    assert.equal(entry.group_value!.tIdx, i % slots, `row ${i} out of order: ${label}`);
    assert.equal(entry.group_value!.dayOfTheWeek, WEEKDAYS[entry.group_value!.dow!], label);
    assert.ok(Number.isInteger(entry.samples) && entry.samples! >= 0, `samples in ${label}`);
    // A slot without observations is null, never 0 - zero would be a real (stopped) speed.
    if (entry.samples === 0) assert.equal(entry.aggregation_value, null, `slot with no samples should be null: ${label}`);
    else assert.ok(typeof entry.aggregation_value === 'number' && entry.aggregation_value > 0, `expected a positive speed: ${label}`);
    samples += entry.samples!;
  });
  assert.equal(meta?.total_samples, samples, 'expected meta.total_samples to equal the sum of samples');
});

Then('only the days of week {string} should have samples', async function (this: CustomWorld, days: string) {
  const withSamples = [...new Set((await entries(this)).filter((e) => e.samples! > 0).map((e) => e.group_value!.dow!))].sort((a, b) => a - b);
  assert.deepEqual(withSamples, days.split(',').map((d) => Number(d.trim())));
});

Then('every day-of-week speed slot should have no samples', async function (this: CustomWorld) {
  assert.equal((await body(this)).meta?.total_samples, 0);
  for (const entry of await entries(this)) {
    assert.equal(entry.samples, 0, JSON.stringify(entry));
    assert.equal(entry.aggregation_value, null, JSON.stringify(entry));
  }
});

Then('the day-of-week speed meta.grouping.zone_ids should be {string}', async function (this: CustomWorld, ids: string) {
  assert.deepEqual((await body(this)).meta?.grouping?.zone_ids, ids.split(',').map((id) => Number(id.trim())));
});

Then('the day-of-week speed total_samples should match the remembered one', async function (this: CustomWorld) {
  assert.equal((await body(this)).meta?.total_samples, remembered(this).meta?.total_samples);
});

Then('the day-of-week speed total_samples should be less than the remembered one', async function (this: CustomWorld) {
  const current = (await body(this)).meta!.total_samples!;
  assert.ok(current > 0 && current < remembered(this).meta!.total_samples!, `expected 0 < ${current} < ${remembered(this).meta!.total_samples}`);
});

// Longer slots are the sample-weighted mean of the shorter remembered slots of the same day.
Then('the day-of-week speeds should be the sample-weighted means of the remembered ones', async function (this: CustomWorld) {
  const fine = remembered(this);
  const ratio = (await body(this)).meta!.grouping!.time_interval! / fine.meta!.grouping!.time_interval!;
  const groups = new Map<string, DowSpeedEntry[]>();
  for (const entry of fine.data ?? []) {
    const k = key(entry.group_value!.dow!, Math.floor(entry.group_value!.tIdx! / ratio));
    groups.set(k, [...(groups.get(k) ?? []), entry]);
  }
  for (const entry of await entries(this)) {
    const expected = weightedMean(groups.get(entryKey(entry)) ?? []);
    assert.equal(entry.samples, expected.samples, `samples for ${entryKey(entry)}`);
    if (expected.value === null) assert.equal(entry.aggregation_value, null, entryKey(entry));
    else assert.ok(close(entry.aggregation_value!, expected.value), `${entryKey(entry)}: ${entry.aggregation_value} vs ${expected.value}`);
  }
});

Then('the day-of-week speeds should equal the remembered kph speeds converted to mph', async function (this: CustomWorld) {
  const kph = remembered(this).data ?? [];
  const mph = await entries(this);
  assert.equal(mph.length, kph.length);
  mph.forEach((entry, i) => {
    assert.deepEqual(entry.group_value, kph[i].group_value);
    assert.equal(entry.samples, kph[i].samples);
    if (kph[i].aggregation_value === null) assert.equal(entry.aggregation_value, null);
    else {
      const expected = kph[i].aggregation_value! / KPH_PER_MPH;
      assert.ok(Math.abs(entry.aggregation_value! - expected) / expected < RELATIVE_TOLERANCE, `${entryKey(entry)}: ${entry.aggregation_value} vs ${expected}`);
    }
  });
});

// In another timezone each slot moves by the UTC offset, wrapping into the neighbouring day.
Then('the day-of-week speeds should equal the remembered ones shifted by {int} hours', async function (this: CustomWorld, hours: number) {
  const base = remembered(this);
  const slots = base.meta!.grouping!.slots_per_day!;
  const shift = (hours * 60) / base.meta!.grouping!.time_interval!;
  const byKey = new Map((await entries(this)).map((e) => [entryKey(e), e]));
  for (const entry of base.data ?? []) {
    const absolute = entry.group_value!.dow! * slots + entry.group_value!.tIdx! + shift;
    const wrapped = ((absolute % (7 * slots)) + 7 * slots) % (7 * slots);
    const target = key(Math.floor(wrapped / slots), wrapped % slots);
    const match = byKey.get(target);
    assert.ok(match, `no row for ${target}`);
    assert.equal(match.samples, entry.samples, `${entryKey(entry)} -> ${target}`);
    assert.equal(match.aggregation_value, entry.aggregation_value, `${entryKey(entry)} -> ${target}`);
  }
});

// Cross-check with /average_speeds/movementwise (group_by=intersection): folding the 7 days of
// each slot together gives the whole range's intersection speed for that slot.
Then('the average speeds should be the sample-weighted means of the remembered days of week per slot', async function (this: CustomWorld) {
  const days = remembered(this).data ?? [];
  const intersection = ((await this.response?.json()) as { data?: SlotEntry[] }).data ?? [];
  assert.ok(intersection.length > 0, 'expected movementwise rows');
  for (const entry of intersection) {
    const tIdx = entry.group_value!.tIdx!;
    const expected = weightedMean(days.filter((d) => d.group_value!.tIdx === tIdx));
    assert.equal(entry.samples, expected.samples, `samples for slot ${tIdx}`);
    if (expected.value === null) assert.equal(entry.aggregation_value, null, `slot ${tIdx}`);
    else assert.ok(close(entry.aggregation_value!, expected.value), `slot ${tIdx}: ${entry.aggregation_value} vs ${expected.value}`);
  }
});

Then('the average speeds should equal the remembered day of week {int} speeds', async function (this: CustomWorld, dow: number) {
  const day = (remembered(this).data ?? []).filter((d) => d.group_value!.dow === dow);
  const intersection = ((await this.response?.json()) as { data?: SlotEntry[] }).data ?? [];
  assert.equal(intersection.length, day.length, 'expected one movementwise row per slot of the day');
  for (const entry of intersection) {
    const match = day.find((d) => d.group_value!.tIdx === entry.group_value!.tIdx);
    assert.ok(match, `no remembered row for slot ${entry.group_value!.tIdx}`);
    assert.equal(entry.samples, match.samples, `samples for slot ${entry.group_value!.tIdx}`);
    if (match.aggregation_value === null) assert.equal(entry.aggregation_value, null);
    else assert.ok(close(entry.aggregation_value!, match.aggregation_value!), `slot ${entry.group_value!.tIdx}: ${entry.aggregation_value} vs ${match.aggregation_value}`);
  }
});
