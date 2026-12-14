import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENTS_SUMMARY_ENDPOINT } from '../../constants';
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
  group_by: 'event_type',
  sid: 'site-247'
};

async function eventsSummary(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_SUMMARY_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

When('I request events summary with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventsSummary(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request events summary without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventsSummary(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request events summary without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventsSummary(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I request events summary with direction filters {string}, {string}, and {string}', async function (this: CustomWorld, d1: string, d2: string, d3: string) {
  const query = `group_by=event_type&sid=site-247&direction[]=${d1}&direction[]=${d2}&direction[]=${d3}`;
  const response = await this.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_SUMMARY_ENDPOINT}?${query}`, authHeaders(this));
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  this.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
});

interface EventsSummaryEntry {
  group_key?: string;
  group_value?: number;
  aggregation_type?: string;
  aggregation_value?: { count?: number; severe_count?: number };
}

interface EventsSummaryBody {
  data?: EventsSummaryEntry[];
  meta?: {
    filtered_count?: number;
    total_groups?: number;
    grouping?: { group_by?: string };
  };
}

Then('the response body should contain event type summary entries', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as EventsSummaryBody;
  assert.ok(Array.isArray(body?.data) && body.data.length > 0, 'expected "data" to be a non-empty array');
  assert.equal(body?.meta?.grouping?.group_by, 'event_type');
  for (const entry of body.data) {
    assert.equal(entry.group_key, 'event_type');
    assert.equal(typeof entry.group_value, 'number');
    assert.equal(entry.aggregation_type, 'count');
    assert.equal(typeof entry.aggregation_value?.count, 'number');
    assert.equal(typeof entry.aggregation_value?.severe_count, 'number');
  }
});
