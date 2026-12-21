import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENTS_DOWWISE_ENDPOINT } from '../../constants';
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
  'timestamp[end]': '{{END}}Z'
};

async function eventDowwise(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_DOWWISE_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

interface EventDowEntry {
  group_key?: string;
  group_value?: { dow?: number; event_type?: number };
  aggregation_type?: string;
  aggregation_value?: number;
  aggregation_field?: string | null;
}

interface EventDowBody {
  data?: EventDowEntry[];
  meta?: { total_groups?: number; grouping?: { timezone?: string } };
}

async function entries(world: CustomWorld): Promise<EventDowEntry[]> {
  const body = (await world.response?.json()) as EventDowBody;
  assert.ok(Array.isArray(body?.data) && body.data.length > 0, 'expected "data" to be a non-empty array');
  return body.data;
}

const numbers = (list: string) => list.split(',').map((v) => Number(v.trim())).sort((a, b) => a - b);
const distinct = (values: number[]) => [...new Set(values)].sort((a, b) => a - b);

When('I request event dowwise averages with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventDowwise(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request event dowwise averages without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventDowwise(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request event dowwise averages without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventDowwise(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the event dowwise averages', async function (this: CustomWorld) {
  this.storedResponses.eventDowwise = await entries(this);
});

Then('the response body should contain event dowwise averages', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventDowBody;
  const data = await entries(this);
  assert.equal(body.meta?.total_groups, data.length, 'expected meta.total_groups to equal the number of entries');
  const seen = new Set<string>();
  for (const entry of data) {
    const label = JSON.stringify(entry);
    assert.deepEqual(Object.keys(entry).sort(), ['aggregation_field', 'aggregation_type', 'aggregation_value', 'group_key', 'group_value'], label);
    assert.equal(entry.group_key, 'dow_wise', label);
    assert.equal(entry.aggregation_type, 'average', label);
    assert.equal(entry.aggregation_field, null, label);
    const { dow, event_type: eventType } = entry.group_value ?? {};
    assert.ok(Number.isInteger(dow) && dow! >= 0 && dow! <= 6, `dow in ${label}`);
    assert.ok(Number.isInteger(eventType) && eventType! >= 0, `event_type in ${label}`);
    assert.ok(typeof entry.aggregation_value === 'number' && entry.aggregation_value >= 0, `aggregation_value in ${label}`);
    const key = `${dow}/${eventType}`;
    assert.ok(!seen.has(key), `duplicate entry for dow ${dow} and event_type ${eventType}`);
    seen.add(key);
  }
});

Then('the event dowwise averages should cover the days of week {string}', async function (this: CustomWorld, days: string) {
  assert.deepEqual(distinct((await entries(this)).map((e) => e.group_value!.dow!)), numbers(days));
});

Then('the event dowwise averages should cover the event types {string}', async function (this: CustomWorld, types: string) {
  assert.deepEqual(distinct((await entries(this)).map((e) => e.group_value!.event_type!)), numbers(types));
});

Then('the event dowwise averages should have one entry per day of week and event type', async function (this: CustomWorld) {
  const data = await entries(this);
  const days = distinct(data.map((e) => e.group_value!.dow!));
  const types = distinct(data.map((e) => e.group_value!.event_type!));
  assert.equal(data.length, days.length * types.length, `expected ${days.length} days x ${types.length} event types`);
});

Then('every event dowwise average should be zero', async function (this: CustomWorld) {
  for (const entry of await entries(this)) assert.equal(entry.aggregation_value, 0, JSON.stringify(entry));
});

Then('some event dowwise averages should be above zero', async function (this: CustomWorld) {
  assert.ok((await entries(this)).some((e) => (e.aggregation_value ?? 0) > 0), 'expected at least one non-zero average');
});

Then('the response body should contain no event dowwise averages', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventDowBody;
  assert.deepEqual(body.data, []);
  assert.equal(body.meta?.total_groups, 0);
});

Then('the event dowwise averages for day of week {int} should match the remembered ones', async function (this: CustomWorld, dow: number) {
  const pick = (list: EventDowEntry[]) =>
    list.filter((e) => e.group_value?.dow === dow).sort((a, b) => a.group_value!.event_type! - b.group_value!.event_type!);
  const current = pick(await entries(this));
  assert.ok(current.length > 0, `expected entries for day of week ${dow}`);
  assert.deepEqual(current, pick(this.storedResponses.eventDowwise as EventDowEntry[]));
});
