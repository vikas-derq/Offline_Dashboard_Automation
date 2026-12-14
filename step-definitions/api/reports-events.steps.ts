import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENTS_REPORT_ENDPOINT } from '../../constants';
import { ENV_CONFIG } from '../../support/env';
import { resolveTestData } from '../../support/testData';
import { CustomWorld } from '../../support/world';

function buildQuery(params: Record<string, string>): string {
  return Object.entries(params)
    .map(([key, value]) => `${key}=${encodeURIComponent(resolveTestData(value))}`)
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
  page_number: '1',
  per_page: '20'
};

async function eventsReport(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_REPORT_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

When('I request the events report with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventsReport(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request the events report without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventsReport(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request the events report without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventsReport(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

type EventRecord = Record<string, unknown>;

interface EventsReportBody {
  data?: EventRecord[];
  meta?: {
    total_count?: number;
    filtered_count?: number;
    pagination?: { page_number?: number; per_page?: number };
  };
}

async function nonEmptyRecords(world: CustomWorld): Promise<EventRecord[]> {
  const body = (await world.response?.json()) as EventsReportBody;
  assert.ok(Array.isArray(body?.data) && body.data.length > 0, 'expected "data" to be a non-empty array');
  return body.data;
}

function isNumericStringOrNull(value: unknown): boolean {
  return value === null || (typeof value === 'string' && !Number.isNaN(Number(value)));
}

// Numeric measurements (speed, pet, ttc, ...) come back as numeric strings or null, not
// numbers as the Swagger example shows.
Then('the response body should contain event records', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventsReportBody;
  const records = await nonEmptyRecords(this);
  assert.equal(typeof body.meta?.total_count, 'number');
  assert.equal(typeof body.meta?.filtered_count, 'number');
  assert.ok(body.meta!.filtered_count! <= body.meta!.total_count!, 'expected filtered_count to not exceed total_count');
  for (const record of records) {
    assert.equal(typeof record.id, 'string');
    assert.equal(typeof record.event_id, 'string');
    assert.equal(typeof record.sid, 'string');
    assert.ok(!Number.isNaN(Date.parse(record.timestamp as string)), 'expected "timestamp" to be a valid date');
    assert.equal(typeof record.event_type, 'number');
    assert.equal(typeof record.day_of_the_week, 'string');
    assert.equal(typeof record.visible, 'boolean');
    assert.equal(typeof record.video_available, 'boolean');
    for (const field of ['speed', 'time_in_red', 'pet', 'ttc', 'gap_time', 'max_speed']) {
      assert.ok(isNumericStringOrNull(record[field]), `expected "${field}" to be a numeric string or null, got ${JSON.stringify(record[field])}`);
    }
  }
});

Then('the response body should contain no event records', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventsReportBody;
  assert.ok(Array.isArray(body?.data) && body.data.length === 0, 'expected "data" to be an empty array');
  assert.equal(body.meta?.filtered_count, 0);
});

Then('every event record should have {string} equal to {string}', async function (this: CustomWorld, field: string, expected: string) {
  for (const record of await nonEmptyRecords(this)) {
    assert.equal(String(record[field]), expected, `record ${record.id} has ${field}=${JSON.stringify(record[field])}`);
  }
});

Then('every event record should have {string} between {int} and {int}', async function (this: CustomWorld, field: string, min: number, max: number) {
  for (const record of await nonEmptyRecords(this)) {
    const value = Number(record[field]);
    assert.ok(value >= min && value <= max, `record ${record.id} has ${field}=${JSON.stringify(record[field])}`);
  }
});

Then('every event record should have a timestamp between {string} and {string}', async function (this: CustomWorld, start: string, end: string) {
  const startMs = Date.parse(resolveTestData(start));
  const endMs = Date.parse(resolveTestData(end));
  for (const record of await nonEmptyRecords(this)) {
    const ts = Date.parse(record.timestamp as string);
    assert.ok(ts >= startMs && ts <= endMs, `record ${record.id} has timestamp ${record.timestamp}`);
  }
});

Then('the response body\'s meta.pagination.page_number should be {int}', async function (this: CustomWorld, pageNumber: number) {
  const body = (await this.response?.json()) as EventsReportBody;
  assert.equal(body.meta?.pagination?.page_number, pageNumber);
});
