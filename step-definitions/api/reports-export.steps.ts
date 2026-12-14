import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { REPORTS_EXPORT_ENDPOINT } from '../../constants';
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
  table: 'events',
  sid: 'site-247'
};

async function reportsExport(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${REPORTS_EXPORT_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  world.contentType = response.headers()['content-type'];
  world.response = {
    status: () => response.status(),
    json: () => Promise.resolve(text ? JSON.parse(text) : null),
    text: () => Promise.resolve(text)
  };
}

When('I request a report export with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await reportsExport(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request a report export without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await reportsExport(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request a report export without the X-FEClient-Key header', async function (this: CustomWorld) {
  await reportsExport(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

Then('the response should be a CSV export with header {string}', async function (this: CustomWorld, expectedHeader: string) {
  assert.ok(this.contentType?.includes('text/csv'), `expected content-type to include "text/csv", got "${this.contentType}"`);
  const text = await this.response?.text();
  const firstLine = text?.split('\n')[0];
  assert.equal(firstLine, expectedHeader);
});
