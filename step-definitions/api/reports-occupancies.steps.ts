import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { OCCUPANCIES_ENDPOINT } from '../../constants';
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

const GROUP_COMPONENTS: Record<string, string[]> = {
  movement: ['approach', 'lane', 'movement_type'],
  lane: ['approach', 'lane'],
  approach: ['approach'],
  intersection: []
};

// Occupancies and samples are floats, so derived values are compared with a small tolerance.
const TOLERANCE = 1e-6;

interface OccupancyMeta {
  occupancy_max?: number | null;
  occupancy_lower?: number | null;
  occupancy_upper?: number | null;
}

interface OccupancyEntry {
  group_key?: string;
  group_value?: Record<string, string | number>;
  aggregation_type?: string;
  aggregation_value?: number | null;
  aggregation_field?: string;
  aggregation_meta?: OccupancyMeta;
  samples?: number;
  days_online?: number;
}

interface OccupancyBody {
  data?: OccupancyEntry[];
  meta?: {
    total_groups?: number;
    total_samples?: number;
    grouping?: {
      time_interval?: number;
      slots_per_day?: number;
      timezone?: string;
      unit?: string;
      occupancy_model?: string;
      bucket_seconds?: number;
      occupancy_note?: string;
      group_by?: string;
      zone_kind?: string;
      group_components?: string[];
      zone_ids?: number[];
      excluded_zone_ids?: number[];
    };
  };
}

async function occupancies(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${OCCUPANCIES_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

async function body(world: CustomWorld): Promise<OccupancyBody> {
  return (await world.response?.json()) as OccupancyBody;
}

async function entries(world: CustomWorld): Promise<OccupancyEntry[]> {
  const data = (await body(world)).data;
  assert.ok(Array.isArray(data) && data.length > 0, 'expected "data" to be a non-empty array');
  return data;
}

function remembered(world: CustomWorld): OccupancyBody {
  const stored = world.storedResponses.occupancies as OccupancyBody | undefined;
  assert.ok(stored, 'expected occupancies to have been remembered');
  return stored;
}

const groupLabel = (entry: OccupancyEntry, components: string[]) => components.map((c) => `${c}=${entry.group_value?.[c]}`).join(',');
const slot = (entry: OccupancyEntry) => entry.group_value!.tIdx as number;
const close = (actual: number | null | undefined, expected: number) => typeof actual === 'number' && Math.abs(actual - expected) < TOLERANCE;
const mean = (values: number[]) => values.reduce((sum, v) => sum + v, 0) / values.length;
const sum = (values: number[]) => values.reduce((total, v) => total + v, 0);

When('I request occupancies with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await occupancies(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request occupancies without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await occupancies(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request occupancies without the X-FEClient-Key header', async function (this: CustomWorld) {
  await occupancies(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the occupancies', async function (this: CustomWorld) {
  this.storedResponses.occupancies = await body(this);
});

// The response is a complete rectangle: one row per group for every one of the day's slots.
Then('the response body should contain a complete occupancy grid grouped by {string} with {int} slots per day', async function (this: CustomWorld, groupBy: string, slots: number) {
  const { meta } = await body(this);
  const data = await entries(this);
  const components = GROUP_COMPONENTS[groupBy];
  assert.ok(components, `unknown group_by "${groupBy}"`);
  const grouping = meta?.grouping;
  assert.equal(grouping?.group_by, groupBy);
  assert.deepEqual(grouping?.group_components, components);
  assert.equal(grouping?.slots_per_day, slots);
  assert.equal(grouping?.time_interval, 1440 / slots);
  assert.equal(grouping?.zone_kind, 'vehicle');
  assert.equal(grouping?.unit, 'percent');
  assert.equal(grouping?.occupancy_model, 'mg_infinity_clamped');
  assert.equal(grouping?.bucket_seconds, 300);
  assert.ok(typeof grouping?.occupancy_note === 'string' && grouping.occupancy_note.startsWith('Estimated'), 'expected the "Estimated" occupancy_note');
  assert.equal(meta?.total_groups, data.length, 'expected meta.total_groups to equal the number of rows');

  const seen = new Set<string>();
  const groups = new Set<string>();
  for (const entry of data) {
    const label = JSON.stringify(entry);
    assert.deepEqual(Object.keys(entry).sort(), ['aggregation_field', 'aggregation_meta', 'aggregation_type', 'aggregation_value', 'days_online', 'group_key', 'group_value', 'samples'], label);
    assert.deepEqual(Object.keys(entry.aggregation_meta ?? {}).sort(), ['occupancy_lower', 'occupancy_max', 'occupancy_upper'], label);
    assert.equal(entry.group_key, `${groupBy}_wise`, label);
    assert.equal(entry.aggregation_type, 'average', label);
    assert.equal(entry.aggregation_field, 'occupancy', label);
    assert.deepEqual(Object.keys(entry.group_value ?? {}).sort(), [...components, 'tIdx'].sort(), label);
    assert.ok(Number.isInteger(slot(entry)) && slot(entry) >= 0 && slot(entry) < slots, `tIdx outside 0-${slots - 1} in ${label}`);
    assert.ok(Number.isInteger(entry.days_online) && entry.days_online! >= 0, `days_online in ${label}`);
    assert.ok(typeof entry.samples === 'number' && entry.samples >= 0, `samples in ${label}`);
    const { occupancy_max: max, occupancy_lower: lower, occupancy_upper: upper } = entry.aggregation_meta!;
    if (entry.days_online === 0) {
      // Never online at that time of day: null, distinct from a real 0.0.
      assert.equal(entry.aggregation_value, null, label);
      assert.deepEqual([max, lower, upper], [null, null, null], label);
      assert.equal(entry.samples, 0, label);
    } else {
      // Clamped to its hard bounds, a percentage, and never above the busiest single zone.
      const value = entry.aggregation_value;
      assert.ok(typeof value === 'number' && value >= 0 && value <= 100, `expected a 0-100 percentage: ${label}`);
      assert.ok(lower! <= value + TOLERANCE && value <= upper! + TOLERANCE, `expected occupancy_lower <= value <= occupancy_upper: ${label}`);
      assert.ok(upper! <= 100 + TOLERANCE, `expected occupancy_upper <= 100: ${label}`);
      assert.ok(value <= max! + TOLERANCE, `expected value <= occupancy_max: ${label}`);
    }
    const key = `${groupLabel(entry, components)}|${slot(entry)}`;
    assert.ok(!seen.has(key), `duplicate row ${key}`);
    seen.add(key);
    groups.add(groupLabel(entry, components));
  }
  assert.equal(data.length, groups.size * slots, `expected ${groups.size} groups x ${slots} slots`);
  assert.ok(close(meta?.total_samples, sum(data.map((e) => e.samples!))), 'expected meta.total_samples to equal the sum of samples');
});

Then('the occupancies should have {int} groups', async function (this: CustomWorld, count: number) {
  const components = (await body(this)).meta!.grouping!.group_components!;
  assert.equal(new Set((await entries(this)).map((e) => groupLabel(e, components))).size, count);
});

Then('every occupancy slot should have {int} days online', async function (this: CustomWorld, days: number) {
  for (const entry of await entries(this)) assert.equal(entry.days_online, days, JSON.stringify(entry));
});

Then('some occupancies should be above zero', async function (this: CustomWorld) {
  assert.ok((await entries(this)).some((e) => (e.aggregation_value ?? 0) > 0), 'expected at least one non-zero occupancy');
});

// Online but nothing inside the zone: a real 0.0, not null.
Then('every occupancy slot should be a real zero', async function (this: CustomWorld) {
  for (const entry of await entries(this)) {
    const label = JSON.stringify(entry);
    assert.ok(entry.days_online! > 0, `expected the site to be online: ${label}`);
    assert.equal(entry.aggregation_value, 0, label);
    assert.equal(entry.samples, 0, label);
  }
});

// Never online at that time of day: null, with no days online.
Then('every occupancy slot should be null with no days online', async function (this: CustomWorld) {
  assert.equal((await body(this)).meta?.total_samples, 0);
  for (const entry of await entries(this)) {
    assert.equal(entry.days_online, 0, JSON.stringify(entry));
    assert.equal(entry.aggregation_value, null, JSON.stringify(entry));
  }
});

Then('only the occupancy slots {int} to {int} should have days online', async function (this: CustomWorld, from: number, to: number) {
  for (const entry of await entries(this)) {
    const inside = slot(entry) >= from && slot(entry) <= to;
    assert.equal(entry.days_online! > 0, inside, `slot ${slot(entry)}: ${JSON.stringify(entry)}`);
  }
});

Then('the occupancy meta.grouping.zone_ids should be {string}', async function (this: CustomWorld, ids: string) {
  assert.deepEqual((await body(this)).meta?.grouping?.zone_ids, ids.split(',').map((id) => Number(id.trim())));
});

// Under group_by=movement a group is a single zone, so the mean and the busiest zone coincide.
Then('every occupancy should equal its occupancy_max', async function (this: CustomWorld) {
  for (const entry of await entries(this)) {
    if (entry.aggregation_value === null) continue;
    assert.ok(close(entry.aggregation_value, entry.aggregation_meta!.occupancy_max!), JSON.stringify(entry));
  }
});

Then('the occupancy total_samples should match the remembered one', async function (this: CustomWorld) {
  assert.ok(close((await body(this)).meta?.total_samples, remembered(this).meta!.total_samples!), 'total_samples changed');
});

Then('the occupancy total_samples should be less than the remembered one', async function (this: CustomWorld) {
  const current = (await body(this)).meta!.total_samples!;
  assert.ok(current > 0 && current < remembered(this).meta!.total_samples!, `expected 0 < ${current} < ${remembered(this).meta!.total_samples}`);
});

// Per the doc, occupancy is computed per zone and then combined: a group reports the mean of its
// zones (bounds too), samples add up, and occupancy_max (the busiest zone, averaged over the
// online days) is at least the busiest zone's average.
Then('the occupancies should be the means of the remembered movement occupancies', async function (this: CustomWorld) {
  const movements = remembered(this).data ?? [];
  const components = (await body(this)).meta!.grouping!.group_components!;
  for (const entry of await entries(this)) {
    const members = movements.filter((m) => slot(m) === slot(entry) && groupLabel(m, components) === groupLabel(entry, components) && m.aggregation_value !== null);
    const label = `${groupLabel(entry, components)}|${slot(entry)}`;
    assert.ok(members.length > 0, `no remembered movements for ${label}`);
    assert.ok(close(entry.aggregation_value, mean(members.map((m) => m.aggregation_value!))), `${label}: value ${entry.aggregation_value}`);
    assert.ok(close(entry.aggregation_meta!.occupancy_lower, mean(members.map((m) => m.aggregation_meta!.occupancy_lower!))), `${label}: occupancy_lower`);
    assert.ok(close(entry.aggregation_meta!.occupancy_upper, mean(members.map((m) => m.aggregation_meta!.occupancy_upper!))), `${label}: occupancy_upper`);
    assert.ok(close(entry.samples, sum(members.map((m) => m.samples!))), `${label}: samples`);
    const busiest = Math.max(...members.map((m) => m.aggregation_value!));
    assert.ok(entry.aggregation_meta!.occupancy_max! >= busiest - TOLERANCE, `${label}: occupancy_max ${entry.aggregation_meta!.occupancy_max} below busiest zone ${busiest}`);
  }
});

// Per the doc, rolling 5-minute slots into a larger interval averages them (occupancy is a
// fraction), unlike the counts reports which sum. Samples still add up.
Then('the occupancies should be the averages of the remembered shorter slots', async function (this: CustomWorld) {
  const fine = remembered(this);
  const current = await body(this);
  const components = current.meta!.grouping!.group_components!;
  const ratio = current.meta!.grouping!.time_interval! / fine.meta!.grouping!.time_interval!;
  for (const entry of await entries(this)) {
    const members = (fine.data ?? []).filter((f) => Math.floor(slot(f) / ratio) === slot(entry) && groupLabel(f, components) === groupLabel(entry, components));
    const label = `${groupLabel(entry, components)}|${slot(entry)}`;
    assert.equal(members.length, ratio, `expected ${ratio} shorter slots for ${label}`);
    assert.ok(close(entry.aggregation_value, mean(members.map((m) => m.aggregation_value!))), `${label}: value ${entry.aggregation_value}`);
    assert.ok(close(entry.samples, sum(members.map((m) => m.samples!))), `${label}: samples`);
  }
});

// The same observations grouped in another timezone land in slots shifted by the UTC offset.
Then('the occupancies should equal the remembered ones shifted by {int} hours', async function (this: CustomWorld, hours: number) {
  const base = remembered(this);
  const components = base.meta!.grouping!.group_components!;
  const slots = base.meta!.grouping!.slots_per_day!;
  const shift = (hours * 60) / base.meta!.grouping!.time_interval!;
  const byKey = new Map((await entries(this)).map((e) => [`${groupLabel(e, components)}|${slot(e)}`, e]));
  for (const entry of base.data ?? []) {
    const key = `${groupLabel(entry, components)}|${(((slot(entry) + shift) % slots) + slots) % slots}`;
    const match = byKey.get(key);
    assert.ok(match, `no row for ${key}`);
    assert.equal(match.days_online, entry.days_online, key);
    // Summation order can differ in the last digit, so values are compared with a tolerance.
    const pairs: [number | null | undefined, number | null | undefined, string][] = [
      [match.aggregation_value, entry.aggregation_value, 'aggregation_value'],
      [match.aggregation_meta?.occupancy_max, entry.aggregation_meta?.occupancy_max, 'occupancy_max'],
      [match.aggregation_meta?.occupancy_lower, entry.aggregation_meta?.occupancy_lower, 'occupancy_lower'],
      [match.aggregation_meta?.occupancy_upper, entry.aggregation_meta?.occupancy_upper, 'occupancy_upper']
    ];
    for (const [actual, expected, field] of pairs) {
      if (expected === null || expected === undefined) assert.equal(actual, expected, `${key}: ${field}`);
      else assert.ok(close(actual, expected), `${key}: ${field} ${actual} vs ${expected}`);
    }
  }
});
