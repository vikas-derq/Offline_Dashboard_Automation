import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { COUNTS_EXPORT_ENDPOINT } from '../../constants';
import { COUNTS_CSV_HEADER, parseCsv } from '../../support/csv';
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
    Accept: 'text/csv',
    'X-FEClient-Key': ENV_CONFIG.feClientKey,
    ...(world.customerApiKey ? { 'X-Customer-API-Key': world.customerApiKey } : {})
  };
}

const VALID_QUERY_PARAMS: Record<string, string> = {
  sid: 'site-247',
  'timestamp[start]': '{{START}}Z',
  'timestamp[end]': '{{END}}Z',
  per_page: '5'
};

async function countsExport(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${COUNTS_EXPORT_ENDPOINT}?${buildQuery(params)}`, headers);
  const text = await response.text();
  world.contentType = response.headers()['content-type'];
  world.storedResponses.contentDisposition = response.headers()['content-disposition'];
  world.response = {
    status: () => response.status(),
    json: () => Promise.resolve(text ? JSON.parse(text) : null),
    text: () => Promise.resolve(text)
  };
}

async function csvRows(world: CustomWorld): Promise<{ header: string[]; rows: string[][] }> {
  const [header, ...rows] = parseCsv((await world.response?.text()) ?? '');
  return { header: header ?? [], rows };
}

async function columnValues(world: CustomWorld, column: string): Promise<string[]> {
  const { header, rows } = await csvRows(world);
  const index = header.indexOf(column);
  assert.ok(index >= 0, `expected CSV column "${column}"`);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  return rows.map((row) => row[index]);
}

When('I request a counts export with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await countsExport(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request a counts export without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await countsExport(this, VALID_QUERY_PARAMS, { Accept: 'text/csv', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request a counts export without the X-FEClient-Key header', async function (this: CustomWorld) {
  await countsExport(this, VALID_QUERY_PARAMS, { Accept: 'text/csv', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the exported count ids', async function (this: CustomWorld) {
  this.storedResponses.exportedCountIds = await columnValues(this, 'id');
});

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const ISO_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

Then('the response should be a counts CSV download', async function (this: CustomWorld) {
  assert.ok(this.contentType?.includes('text/csv'), `expected content-type text/csv, got "${this.contentType}"`);
  const disposition = this.storedResponses.contentDisposition as string | undefined;
  assert.match(disposition ?? '', /^attachment; filename="counts_\d{8}_\d{6}\.csv"/);
  const { header, rows } = await csvRows(this);
  assert.equal(header.join(','), COUNTS_CSV_HEADER);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  for (const row of rows) assert.equal(row.length, header.length, `row ${row[0]} has ${row.length} columns`);
});

Then('the counts CSV download should have {int} rows', async function (this: CustomWorld, expected: number) {
  const { rows } = await csvRows(this);
  assert.equal(rows.length, expected);
});

Then('the counts CSV download should have between {int} and {int} rows', async function (this: CustomWorld, min: number, max: number) {
  const { rows } = await csvRows(this);
  assert.ok(rows.length >= min && rows.length <= max, `expected ${min}-${max} rows, got ${rows.length}`);
});

// Empty results are a 0-byte file: no header row either.
Then('the counts CSV download should be completely empty', async function (this: CustomWorld) {
  assert.ok(this.contentType?.includes('text/csv'), `expected content-type text/csv, got "${this.contentType}"`);
  assert.equal(await this.response?.text(), '');
});

Then('every counts CSV row should be well-formed for sid {string}', async function (this: CustomWorld, sid: string) {
  const { header, rows } = await csvRows(this);
  const col = (name: string) => (row: string[]) => row[header.indexOf(name)];
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  assert.equal(new Set(rows.map(col('id'))).size, rows.length, 'expected unique ids');
  for (const row of rows) {
    const id = col('id')(row);
    assert.match(id, UUID);
    assert.equal(col('sid')(row), sid, `row ${id}`);
    for (const name of ['camera_id', 'grid_id', 'zone_id']) assert.match(col(name)(row), /^\d+$/, `row ${id} has ${name} ${col(name)(row)}`);
    assert.ok(col('class_type')(row).length > 0, `row ${id} has no class_type`);
    for (const name of ['timestamp', 'created_at', 'updated_at']) assert.match(col(name)(row), ISO_TIMESTAMP, `row ${id} has ${name} ${col(name)(row)}`);
    for (const name of ['waiting_time', 'avg_speed']) {
      const value = col(name)(row);
      assert.ok(value === '' || !Number.isNaN(Number(value)), `row ${id} has non-numeric ${name} ${value}`);
    }
    assert.ok(['true', 'false'].includes(col('camera_moved')(row)), `row ${id} has camera_moved ${col('camera_moved')(row)}`);
  }
});

Then('the counts CSV rows should be ordered by newest timestamp first', async function (this: CustomWorld) {
  const timestamps = await columnValues(this, 'timestamp');
  for (let i = 1; i < timestamps.length; i++) assert.ok(timestamps[i - 1] >= timestamps[i], `${timestamps[i - 1]} before ${timestamps[i]}`);
});

Then('every counts CSV row should have {string} equal to {string}', async function (this: CustomWorld, column: string, expected: string) {
  for (const value of await columnValues(this, column)) assert.equal(value, expected);
});

Then('every counts CSV row should have {string} starting with {string}', async function (this: CustomWorld, column: string, prefix: string) {
  for (const value of await columnValues(this, column)) assert.ok(value.startsWith(prefix), `expected ${column} to start with ${prefix}, got ${value}`);
});

Then('every counts CSV row should have {string} in {string}', async function (this: CustomWorld, column: string, allowed: string) {
  const values = allowed.split(',').map((v) => v.trim());
  for (const value of await columnValues(this, column)) assert.ok(values.includes(value), `expected ${column} in [${allowed}], got ${value}`);
});

Then('every counts CSV row should have {string} between {float} and {float}', async function (this: CustomWorld, column: string, min: number, max: number) {
  for (const value of await columnValues(this, column)) {
    assert.ok(Number(value) >= min && Number(value) <= max, `expected ${column} between ${min} and ${max}, got ${value}`);
  }
});

Then('every counts CSV row should have a timestamp between {string} and {string}', async function (this: CustomWorld, start: string, end: string) {
  const from = new Date(resolveTestData(start)).getTime();
  const to = new Date(resolveTestData(end)).getTime();
  for (const value of await columnValues(this, 'timestamp')) {
    const time = new Date(value).getTime();
    assert.ok(time >= from && time <= to, `timestamp ${value} outside ${resolveTestData(start)} - ${resolveTestData(end)}`);
  }
});

Then('the exported count ids should match the remembered ones', async function (this: CustomWorld) {
  assert.deepEqual(await columnValues(this, 'id'), this.storedResponses.exportedCountIds);
});

Then('the response body should contain the error {string}', async function (this: CustomWorld, expected: string) {
  const body = (await this.response?.json()) as { error?: string };
  assert.equal(body.error, expected);
});
