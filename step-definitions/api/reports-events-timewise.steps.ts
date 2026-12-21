import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENTS_TIMEWISE_ENDPOINT } from '../../constants';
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

// Averages are floats (e.g. 4.800000000000001), so sums are compared with a small tolerance.
const TOLERANCE = 1e-6;

async function eventTimewise(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_TIMEWISE_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

interface EventTimeEntry {
  group_key?: string;
  group_value?: { time_index?: number; event_type?: number };
  aggregation_type?: string;
  aggregation_value?: number;
  aggregation_field?: string | null;
}

interface EventTimeBody {
  data?: EventTimeEntry[];
  meta?: { total_groups?: number; grouping?: { time_interval?: number; timezone?: string } };
}

interface RememberedTimewise {
  interval: number;
  values: Map<string, number>;
}

async function body(world: CustomWorld): Promise<EventTimeBody> {
  return (await world.response?.json()) as EventTimeBody;
}

async function entries(world: CustomWorld): Promise<EventTimeEntry[]> {
  const data = (await body(world)).data;
  assert.ok(Array.isArray(data) && data.length > 0, 'expected "data" to be a non-empty array');
  return data;
}

const key = (timeIndex: number, eventType: number) => `${timeIndex}/${eventType}`;
const numbers = (list: string) => list.split(',').map((v) => Number(v.trim())).sort((a, b) => a - b);
const distinct = (values: number[]) => [...new Set(values)].sort((a, b) => a - b);

async function asMap(world: CustomWorld): Promise<RememberedTimewise> {
  const interval = (await body(world)).meta?.grouping?.time_interval;
  assert.ok(interval, 'expected meta.grouping.time_interval');
  const values = new Map<string, number>();
  for (const entry of await entries(world)) values.set(key(entry.group_value!.time_index!, entry.group_value!.event_type!), entry.aggregation_value!);
  return { interval, values };
}

function remembered(world: CustomWorld): RememberedTimewise {
  const stored = world.storedResponses.eventTimewise as RememberedTimewise | undefined;
  assert.ok(stored, 'expected event timewise averages to have been remembered');
  return stored;
}

When('I request event timewise averages with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventTimewise(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request event timewise averages without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventTimewise(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request event timewise averages without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventTimewise(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the event timewise averages', async function (this: CustomWorld) {
  this.storedResponses.eventTimewise = await asMap(this);
});

Then('the response body should contain event timewise averages for {int}-minute buckets', async function (this: CustomWorld, interval: number) {
  const { meta } = await body(this);
  const data = await entries(this);
  assert.equal(meta?.grouping?.time_interval, interval);
  assert.equal(meta?.total_groups, data.length, 'expected meta.total_groups to equal the number of entries');
  const buckets = 1440 / interval;
  const seen = new Set<string>();
  for (const entry of data) {
    const label = JSON.stringify(entry);
    assert.deepEqual(Object.keys(entry).sort(), ['aggregation_field', 'aggregation_type', 'aggregation_value', 'group_key', 'group_value'], label);
    assert.equal(entry.group_key, 'time_bucket', label);
    assert.equal(entry.aggregation_type, 'average', label);
    assert.equal(entry.aggregation_field, null, label);
    const { time_index: timeIndex, event_type: eventType } = entry.group_value ?? {};
    assert.ok(Number.isInteger(timeIndex) && timeIndex! >= 0 && timeIndex! < buckets, `time_index outside 0-${buckets - 1} in ${label}`);
    assert.ok(Number.isInteger(eventType) && eventType! >= 0, `event_type in ${label}`);
    assert.ok(typeof entry.aggregation_value === 'number' && entry.aggregation_value >= 0, `aggregation_value in ${label}`);
    assert.ok(!seen.has(key(timeIndex!, eventType!)), `duplicate entry for time_index ${timeIndex} and event_type ${eventType}`);
    seen.add(key(timeIndex!, eventType!));
  }
});

// Every bucket of the day is reported for every event type, even when its average is 0.
Then('the event timewise averages should cover every bucket of the day for each event type', async function (this: CustomWorld) {
  const { meta } = await body(this);
  const data = await entries(this);
  const buckets = 1440 / meta!.grouping!.time_interval!;
  const types = distinct(data.map((e) => e.group_value!.event_type!));
  assert.equal(data.length, buckets * types.length, `expected ${buckets} buckets x ${types.length} event types`);
});

Then('the event timewise averages should cover the event types {string}', async function (this: CustomWorld, types: string) {
  assert.deepEqual(distinct((await entries(this)).map((e) => e.group_value!.event_type!)), numbers(types));
});

Then('some event timewise averages should be above zero', async function (this: CustomWorld) {
  assert.ok((await entries(this)).some((e) => (e.aggregation_value ?? 0) > 0), 'expected at least one non-zero average');
});

Then('the response body should contain no event timewise averages', async function (this: CustomWorld) {
  const { data, meta } = await body(this);
  assert.deepEqual(data, []);
  assert.equal(meta?.total_groups, 0);
});

// Finer buckets inside an hour must add up to the remembered (coarser) bucket's average.
Then('the event timewise averages should add up to the remembered coarser buckets', async function (this: CustomWorld) {
  const coarse = remembered(this);
  const fine = await asMap(this);
  const perCoarse = coarse.interval / fine.interval;
  const sums = new Map<string, number>();
  for (const [k, value] of fine.values) {
    const [timeIndex, eventType] = k.split('/').map(Number);
    const coarseKey = key(Math.floor(timeIndex / perCoarse), eventType);
    sums.set(coarseKey, (sums.get(coarseKey) ?? 0) + value);
  }
  assert.equal(sums.size, coarse.values.size, 'expected the same buckets and event types');
  for (const [k, expected] of coarse.values) {
    assert.ok(Math.abs((sums.get(k) ?? NaN) - expected) < TOLERANCE, `bucket/event_type ${k}: ${sums.get(k)} vs ${expected}`);
  }
});

// The same events grouped in another timezone land in buckets shifted by the UTC offset.
Then('the event timewise averages should equal the remembered ones shifted by {int} hours', async function (this: CustomWorld, hours: number) {
  const base = remembered(this);
  const shifted = await asMap(this);
  const buckets = 1440 / base.interval;
  const shift = (hours * 60) / base.interval;
  assert.equal(shifted.values.size, base.values.size);
  for (const [k, expected] of base.values) {
    const [timeIndex, eventType] = k.split('/').map(Number);
    const target = key((((timeIndex + shift) % buckets) + buckets) % buckets, eventType);
    assert.ok(Math.abs((shifted.values.get(target) ?? NaN) - expected) < TOLERANCE, `${k} -> ${target}: ${shifted.values.get(target)} vs ${expected}`);
  }
});

// Cross-check with /events/dowwise: over one day, the timewise averages per event type add up
// to that day's dowwise average (both are counts per day of data).
Then('the remembered event timewise averages should add up to the day of week {int} averages', async function (this: CustomWorld, dow: number) {
  const totals = new Map<number, number>();
  for (const [k, value] of remembered(this).values) {
    const eventType = Number(k.split('/')[1]);
    totals.set(eventType, (totals.get(eventType) ?? 0) + value);
  }
  const dowEntries = ((await this.response?.json()) as { data?: { group_value?: { dow?: number; event_type?: number }; aggregation_value?: number }[] }).data ?? [];
  const forDay = dowEntries.filter((e) => e.group_value?.dow === dow);
  assert.equal(forDay.length, totals.size, `expected one dowwise entry per event type for day of week ${dow}`);
  for (const entry of forDay) {
    const eventType = entry.group_value!.event_type!;
    assert.ok(Math.abs((totals.get(eventType) ?? NaN) - entry.aggregation_value!) < TOLERANCE, `event_type ${eventType}: ${totals.get(eventType)} vs ${entry.aggregation_value}`);
  }
});
