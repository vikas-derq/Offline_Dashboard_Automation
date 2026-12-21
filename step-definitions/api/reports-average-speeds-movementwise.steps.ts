import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { AVERAGE_SPEEDS_MOVEMENTWISE_ENDPOINT } from '../../constants';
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

// The backend converts with 1.60934 rather than the exact 1.609344 km per mile, so the mph check
// uses a relative tolerance; sums of floats use an absolute one.
const KPH_PER_MPH = 1.609344;
const RELATIVE_TOLERANCE = 1e-5;
const TOLERANCE = 1e-6;

interface SpeedEntry {
  group_key?: string;
  group_value?: Record<string, string | number>;
  aggregation_type?: string;
  aggregation_value?: number | null;
  aggregation_field?: string;
  samples?: number;
}

interface SpeedBody {
  data?: SpeedEntry[];
  meta?: {
    total_groups?: number;
    total_samples?: number;
    grouping?: {
      time_interval?: number;
      slots_per_day?: number;
      timezone?: string;
      speed_unit?: string;
      group_by?: string;
      zone_kind?: string;
      group_components?: string[];
      zone_ids?: number[];
      excluded_zone_ids?: number[];
    };
  };
}

async function averageSpeeds(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${AVERAGE_SPEEDS_MOVEMENTWISE_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

async function body(world: CustomWorld): Promise<SpeedBody> {
  return (await world.response?.json()) as SpeedBody;
}

async function entries(world: CustomWorld): Promise<SpeedEntry[]> {
  const data = (await body(world)).data;
  assert.ok(Array.isArray(data) && data.length > 0, 'expected "data" to be a non-empty array');
  return data;
}

function remembered(world: CustomWorld): SpeedBody {
  const stored = world.storedResponses.averageSpeeds as SpeedBody | undefined;
  assert.ok(stored, 'expected average speeds to have been remembered');
  return stored;
}

const groupLabel = (entry: SpeedEntry, components: string[]) => components.map((c) => `${c}=${entry.group_value?.[c]}`).join(',');
const slot = (entry: SpeedEntry) => entry.group_value!.tIdx as number;
const close = (actual: number, expected: number) => Math.abs(actual - expected) < TOLERANCE;

When('I request average speeds by movement with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await averageSpeeds(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request average speeds by movement without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await averageSpeeds(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request average speeds by movement without the X-FEClient-Key header', async function (this: CustomWorld) {
  await averageSpeeds(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the average speeds', async function (this: CustomWorld) {
  this.storedResponses.averageSpeeds = await body(this);
});

// The response is a complete rectangle: one row per group for every one of the day's slots.
Then('the response body should contain a complete average speed grid grouped by {string} with {int} slots per day', async function (this: CustomWorld, groupBy: string, slots: number) {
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
  assert.equal(meta?.total_groups, data.length, 'expected meta.total_groups to equal the number of rows');

  const seen = new Set<string>();
  const groups = new Set<string>();
  let samples = 0;
  for (const entry of data) {
    const label = JSON.stringify(entry);
    assert.deepEqual(Object.keys(entry).sort(), ['aggregation_field', 'aggregation_type', 'aggregation_value', 'group_key', 'group_value', 'samples'], label);
    assert.equal(entry.group_key, `${groupBy}_wise`, label);
    assert.equal(entry.aggregation_type, 'average', label);
    assert.equal(entry.aggregation_field, 'avg_speed', label);
    assert.deepEqual(Object.keys(entry.group_value ?? {}).sort(), [...components, 'tIdx'].sort(), label);
    assert.ok(Number.isInteger(slot(entry)) && slot(entry) >= 0 && slot(entry) < slots, `tIdx outside 0-${slots - 1} in ${label}`);
    assert.ok(Number.isInteger(entry.samples) && entry.samples! >= 0, `samples in ${label}`);
    // A slot without observations is null, never 0 - zero would be a real (stopped) speed.
    if (entry.samples === 0) assert.equal(entry.aggregation_value, null, `slot with no samples should be null: ${label}`);
    else assert.ok(typeof entry.aggregation_value === 'number' && entry.aggregation_value > 0, `expected a positive speed: ${label}`);
    const key = `${groupLabel(entry, components)}|${slot(entry)}`;
    assert.ok(!seen.has(key), `duplicate row ${key}`);
    seen.add(key);
    groups.add(groupLabel(entry, components));
    samples += entry.samples!;
  }
  assert.equal(data.length, groups.size * slots, `expected ${groups.size} groups x ${slots} slots`);
  assert.equal(meta?.total_samples, samples, 'expected meta.total_samples to equal the sum of samples');
});

Then('the average speeds should have {int} groups', async function (this: CustomWorld, count: number) {
  const { meta } = await body(this);
  const components = meta!.grouping!.group_components!;
  assert.equal(new Set((await entries(this)).map((e) => groupLabel(e, components))).size, count);
});

Then('some average speed slots should have samples', async function (this: CustomWorld) {
  assert.ok((await body(this)).meta!.total_samples! > 0, 'expected some samples');
});

// An empty range still returns the full grid, with every slot null and no samples.
Then('every average speed slot should have no samples', async function (this: CustomWorld) {
  const { meta } = await body(this);
  assert.equal(meta?.total_samples, 0);
  for (const entry of await entries(this)) {
    assert.equal(entry.samples, 0, JSON.stringify(entry));
    assert.equal(entry.aggregation_value, null, JSON.stringify(entry));
  }
});

Then('the average speed meta.grouping.zone_ids should be {string}', async function (this: CustomWorld, ids: string) {
  assert.deepEqual((await body(this)).meta?.grouping?.zone_ids, ids.split(',').map((id) => Number(id.trim())));
});

Then('the average speed total_samples should match the remembered one', async function (this: CustomWorld) {
  assert.equal((await body(this)).meta?.total_samples, remembered(this).meta?.total_samples);
});

Then('the average speed total_samples should be less than the remembered one', async function (this: CustomWorld) {
  const current = (await body(this)).meta!.total_samples!;
  assert.ok(current > 0 && current < remembered(this).meta!.total_samples!, `expected 0 < ${current} < ${remembered(this).meta!.total_samples}`);
});

// Coarser groups (or longer slots) are the sample-weighted mean of the finer remembered rows they
// contain: SUM(value * samples) / SUM(samples), with the samples adding up too.
Then('the average speeds should be the sample-weighted means of the remembered ones', async function (this: CustomWorld) {
  const coarse = await body(this);
  const fine = remembered(this);
  const components = coarse.meta!.grouping!.group_components!;
  const ratio = coarse.meta!.grouping!.time_interval! / fine.meta!.grouping!.time_interval!;
  const sums = new Map<string, { weighted: number; samples: number }>();
  for (const entry of fine.data ?? []) {
    const key = `${groupLabel(entry, components)}|${Math.floor(slot(entry) / ratio)}`;
    const sum = sums.get(key) ?? { weighted: 0, samples: 0 };
    sum.samples += entry.samples ?? 0;
    sum.weighted += (entry.aggregation_value ?? 0) * (entry.samples ?? 0);
    sums.set(key, sum);
  }
  for (const entry of coarse.data ?? []) {
    const key = `${groupLabel(entry, components)}|${slot(entry)}`;
    const sum = sums.get(key);
    assert.ok(sum, `no remembered rows for ${key}`);
    assert.equal(entry.samples, sum.samples, `samples for ${key}`);
    if (sum.samples === 0) assert.equal(entry.aggregation_value, null, key);
    else assert.ok(close(entry.aggregation_value!, sum.weighted / sum.samples), `${key}: ${entry.aggregation_value} vs ${sum.weighted / sum.samples}`);
  }
});

Then('the average speeds should equal the remembered kph speeds converted to mph', async function (this: CustomWorld) {
  const kph = remembered(this).data ?? [];
  const mph = await entries(this);
  assert.equal(mph.length, kph.length);
  mph.forEach((entry, i) => {
    assert.deepEqual(entry.group_value, kph[i].group_value);
    assert.equal(entry.samples, kph[i].samples);
    if (kph[i].aggregation_value === null) assert.equal(entry.aggregation_value, null);
    else {
      const expected = kph[i].aggregation_value! / KPH_PER_MPH;
      assert.ok(Math.abs(entry.aggregation_value! - expected) / expected < RELATIVE_TOLERANCE, `${JSON.stringify(entry.group_value)}: ${entry.aggregation_value} vs ${expected}`);
    }
  });
});

// The same observations grouped in another timezone land in slots shifted by the UTC offset.
Then('the average speeds should equal the remembered ones shifted by {int} hours', async function (this: CustomWorld, hours: number) {
  const base = remembered(this);
  const shifted = await body(this);
  const components = base.meta!.grouping!.group_components!;
  const slots = base.meta!.grouping!.slots_per_day!;
  const shift = (hours * 60) / base.meta!.grouping!.time_interval!;
  const byKey = new Map((shifted.data ?? []).map((e) => [`${groupLabel(e, components)}|${slot(e)}`, e]));
  for (const entry of base.data ?? []) {
    const key = `${groupLabel(entry, components)}|${(((slot(entry) + shift) % slots) + slots) % slots}`;
    const match = byKey.get(key);
    assert.ok(match, `no row for ${key}`);
    assert.equal(match.samples, entry.samples, key);
    assert.equal(match.aggregation_value, entry.aggregation_value, key);
  }
});
