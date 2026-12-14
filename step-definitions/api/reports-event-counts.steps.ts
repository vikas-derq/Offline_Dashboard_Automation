import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENT_COUNTS_ENDPOINT } from '../../constants';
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
  sid: 'site-247'
};

async function eventCounts(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENT_COUNTS_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

When('I request event counts with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventCounts(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request event counts without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventCounts(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request event counts without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventCounts(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I request event counts with {int} class_type filters', async function (this: CustomWorld, count: number) {
  const classTypes = ['vehicle', 'pedestrian', 'bicycle', 'car'].slice(0, count);
  const query = `sid=site-247&${classTypes.map((c) => `class_type[]=${c}`).join('&')}`;
  const response = await this.api.get(ENV_CONFIG.altApiUrl, `${EVENT_COUNTS_ENDPOINT}?${query}`, authHeaders(this));
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  this.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
});

interface EventCountRecord {
  id?: string;
  sid?: string;
  camera_id?: string;
  grid_id?: string;
  class_type?: string;
  zone_id?: string;
  timestamp?: string;
  waiting_time?: string;
  avg_speed?: string;
  camera_moved?: boolean;
  created_at?: string;
  updated_at?: string;
}

interface EventCountsBody {
  data?: EventCountRecord[];
  meta?: {
    pagination?: { page_number?: number; per_page?: number; total_pages?: number };
  };
}

Then('the response body should contain event count records', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventCountsBody;
  assert.ok(Array.isArray(body?.data) && body.data.length > 0, 'expected "data" to be a non-empty array');
  for (const entry of body.data) {
    assert.equal(typeof entry.id, 'string');
    assert.equal(typeof entry.sid, 'string');
    assert.equal(typeof entry.class_type, 'string');
    assert.equal(typeof entry.timestamp, 'string');
    assert.equal(typeof entry.camera_moved, 'boolean');
  }
});

Then('the response body should contain no event count records', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventCountsBody;
  assert.ok(Array.isArray(body?.data) && body.data.length === 0, 'expected "data" to be an empty array');
});
