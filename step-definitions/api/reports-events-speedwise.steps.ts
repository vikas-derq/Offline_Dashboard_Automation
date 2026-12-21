import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENTS_SPEEDWISE_ENDPOINT } from '../../constants';
import { ENV_CONFIG } from '../../support/env';
import { resolveTestData } from '../../support/testData';
import { CustomWorld } from '../../support/world';

// rowsHash() can't hold duplicate keys, so an array param (key ending in "[]") takes a
// comma-separated value that is sent as one query param per value. speed_buckets is a plain
// comma-separated string, so it is sent as-is.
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
  'timestamp[end]': '{{END}}Z'
};

// Averages are floats (e.g. 49.59999999999999), so sums are compared with a small tolerance.
const TOLERANCE = 1e-6;

async function eventSpeedwise(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_SPEEDWISE_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

interface EventSpeedEntry {
  group_key?: string;
  group_value?: { speed_bucket?: number; event_type?: number };
  aggregation_type?: string;
  aggregation_value?: number;
  aggregation_field?: string | null;
}

interface EventSpeedBody {
  data?: EventSpeedEntry[];
  meta?: { total_groups?: number; grouping?: { timezone?: string; speed_unit?: string } };
}

async function body(world: CustomWorld): Promise<EventSpeedBody> {
  return (await world.response?.json()) as EventSpeedBody;
}

async function entries(world: CustomWorld): Promise<EventSpeedEntry[]> {
  const data = (await body(world)).data;
  assert.ok(Array.isArray(data) && data.length > 0, 'expected "data" to be a non-empty array');
  return data;
}

const key = (bucket: number, eventType: number) => `${bucket}/${eventType}`;
const numbers = (list: string) => list.split(',').map((v) => Number(v.trim())).sort((a, b) => a - b);
const distinct = (values: number[]) => [...new Set(values)].sort((a, b) => a - b);
const close = (actual: number | undefined, expected: number | undefined) => actual !== undefined && expected !== undefined && Math.abs(actual - expected) < TOLERANCE;

async function asMap(world: CustomWorld): Promise<Map<string, number>> {
  const values = new Map<string, number>();
  for (const entry of await entries(world)) values.set(key(entry.group_value!.speed_bucket!, entry.group_value!.event_type!), entry.aggregation_value!);
  return values;
}

function totalsPerEventType(values: Map<string, number>): Map<number, number> {
  const totals = new Map<number, number>();
  for (const [k, value] of values) {
    const eventType = Number(k.split('/')[1]);
    totals.set(eventType, (totals.get(eventType) ?? 0) + value);
  }
  return totals;
}

function remembered(world: CustomWorld): Map<string, number> {
  const stored = world.storedResponses.eventSpeedwise as Map<string, number> | undefined;
  assert.ok(stored, 'expected event speedwise averages to have been remembered');
  return stored;
}

When('I request event speedwise averages with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventSpeedwise(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request event speedwise averages without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventSpeedwise(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request event speedwise averages without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventSpeedwise(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the event speedwise averages', async function (this: CustomWorld) {
  this.storedResponses.eventSpeedwise = await asMap(this);
});

// N thresholds give N buckets (the last one is open-ended), reported for every event type.
Then('the response body should contain event speedwise averages for {int} speed buckets', async function (this: CustomWorld, buckets: number) {
  const { meta } = await body(this);
  const data = await entries(this);
  assert.equal(meta?.total_groups, data.length, 'expected meta.total_groups to equal the number of entries');
  const seen = new Set<string>();
  for (const entry of data) {
    const label = JSON.stringify(entry);
    assert.deepEqual(Object.keys(entry).sort(), ['aggregation_field', 'aggregation_type', 'aggregation_value', 'group_key', 'group_value'], label);
    assert.equal(entry.group_key, 'speed_bucket', label);
    assert.equal(entry.aggregation_type, 'average', label);
    assert.equal(entry.aggregation_field, null, label);
    const { speed_bucket: bucket, event_type: eventType } = entry.group_value ?? {};
    assert.ok(Number.isInteger(bucket) && bucket! >= 0 && bucket! < buckets, `speed_bucket outside 0-${buckets - 1} in ${label}`);
    assert.ok(Number.isInteger(eventType) && eventType! >= 0, `event_type in ${label}`);
    assert.ok(typeof entry.aggregation_value === 'number' && entry.aggregation_value >= 0, `aggregation_value in ${label}`);
    assert.ok(!seen.has(key(bucket!, eventType!)), `duplicate entry for speed_bucket ${bucket} and event_type ${eventType}`);
    seen.add(key(bucket!, eventType!));
  }
  const types = distinct(data.map((e) => e.group_value!.event_type!));
  assert.equal(data.length, buckets * types.length, `expected ${buckets} buckets x ${types.length} event types`);
});

Then('the event speedwise averages should cover the event types {string}', async function (this: CustomWorld, types: string) {
  assert.deepEqual(distinct((await entries(this)).map((e) => e.group_value!.event_type!)), numbers(types));
});

Then('some event speedwise averages should be above zero', async function (this: CustomWorld) {
  assert.ok((await entries(this)).some((e) => (e.aggregation_value ?? 0) > 0), 'expected at least one non-zero average');
});

Then('the response body\'s meta.grouping.speed_unit should be {string}', async function (this: CustomWorld, unit: string) {
  assert.equal((await body(this)).meta?.grouping?.speed_unit, unit);
});

Then('the response body should contain no event speedwise averages', async function (this: CustomWorld) {
  const { data, meta } = await body(this);
  assert.deepEqual(data, []);
  assert.equal(meta?.total_groups, 0);
});

// Bucketing only splits events by speed, so as long as the first threshold is 0 every event is
// counted once and the total per event type doesn't depend on the thresholds, unit or timezone.
Then('the event speedwise totals per event type should match the remembered ones', async function (this: CustomWorld) {
  const expected = totalsPerEventType(remembered(this));
  const actual = totalsPerEventType(await asMap(this));
  assert.deepEqual([...actual.keys()].sort(), [...expected.keys()].sort());
  for (const [eventType, total] of expected) assert.ok(close(actual.get(eventType), total), `event_type ${eventType}: ${actual.get(eventType)} vs ${total}`);
});

// Thresholds that start above 0 leave out slower events: the total drops by exactly what the
// remembered (0-based) bucket 0 held, when both requests share the same lower thresholds.
Then('the event speedwise totals per event type should equal the remembered ones without bucket {int}', async function (this: CustomWorld, bucket: number) {
  const base = remembered(this);
  const expected = totalsPerEventType(base);
  const actual = totalsPerEventType(await asMap(this));
  for (const [eventType, total] of expected) {
    const withoutBucket = total - (base.get(key(bucket, eventType)) ?? 0);
    assert.ok(close(actual.get(eventType), withoutBucket), `event_type ${eventType}: ${actual.get(eventType)} vs ${withoutBucket}`);
  }
});

Then('the event speedwise bucket {int} should equal the remembered bucket {int}', async function (this: CustomWorld, bucket: number, rememberedBucket: number) {
  const base = remembered(this);
  const current = await asMap(this);
  for (const [k, value] of current) {
    const [b, eventType] = k.split('/').map(Number);
    if (b === bucket) assert.ok(close(value, base.get(key(rememberedBucket, eventType))), `event_type ${eventType}: ${value} vs ${base.get(key(rememberedBucket, eventType))}`);
  }
});

Then('the event speedwise bucket {int} should equal the remembered buckets {int} to {int} combined', async function (this: CustomWorld, bucket: number, from: number, to: number) {
  const base = remembered(this);
  const current = await asMap(this);
  for (const [k, value] of current) {
    const [b, eventType] = k.split('/').map(Number);
    if (b !== bucket) continue;
    let sum = 0;
    for (let i = from; i <= to; i++) sum += base.get(key(i, eventType)) ?? 0;
    assert.ok(close(value, sum), `event_type ${eventType}: ${value} vs ${sum}`);
  }
});

// Cross-check with /events/timewise: both report average events per day, so for each vehicle
// event type the speed buckets add up to the same total as the time buckets.
Then('the event speedwise totals per event type should match the remembered event timewise totals', async function (this: CustomWorld) {
  const timewise = this.storedResponses.eventTimewise as { values: Map<string, number> } | undefined;
  assert.ok(timewise, 'expected event timewise averages to have been remembered');
  const timeTotals = new Map<number, number>();
  for (const [k, value] of timewise.values) {
    const eventType = Number(k.split('/')[1]);
    timeTotals.set(eventType, (timeTotals.get(eventType) ?? 0) + value);
  }
  for (const [eventType, total] of totalsPerEventType(await asMap(this))) {
    assert.ok(close(total, timeTotals.get(eventType)), `event_type ${eventType}: ${total} vs ${timeTotals.get(eventType)}`);
  }
});
