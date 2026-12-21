import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { AGGREGATED_COUNTS_EXPORT_ENDPOINT } from '../../constants';
import { AGGREGATED_COUNTS_CSV_HEADER, parseCsv } from '../../support/csv';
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

async function aggregatedCountsExport(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${AGGREGATED_COUNTS_EXPORT_ENDPOINT}?${buildQuery(params)}`, headers);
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

async function nonEmptyRows(world: CustomWorld): Promise<{ header: string[]; rows: string[][]; col: (name: string) => (row: string[]) => string }> {
  const { header, rows } = await csvRows(world);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  const col = (name: string) => {
    const index = header.indexOf(name);
    assert.ok(index >= 0, `expected CSV column "${name}"`);
    return (row: string[]) => row[index];
  };
  return { header, rows, col };
}

When('I request an aggregated counts export with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await aggregatedCountsExport(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request an aggregated counts export without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await aggregatedCountsExport(this, VALID_QUERY_PARAMS, { Accept: 'text/csv', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request an aggregated counts export without the X-FEClient-Key header', async function (this: CustomWorld) {
  await aggregatedCountsExport(this, VALID_QUERY_PARAMS, { Accept: 'text/csv', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the aggregated counts CSV rows', async function (this: CustomWorld) {
  this.storedResponses.aggregatedCountsRows = (await nonEmptyRows(this)).rows;
});

Then('the response should be an aggregated counts CSV download', async function (this: CustomWorld) {
  assert.ok(this.contentType?.includes('text/csv'), `expected content-type text/csv, got "${this.contentType}"`);
  const disposition = this.storedResponses.contentDisposition as string | undefined;
  assert.match(disposition ?? '', /^attachment; filename="aggregated_counts_\d{8}_\d{6}\.csv"/);
  const { header, rows } = await csvRows(this);
  assert.equal(header.join(','), AGGREGATED_COUNTS_CSV_HEADER);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  for (const row of rows) assert.equal(row.length, header.length, `row ${row.join(',')} has ${row.length} columns`);
});

Then('the aggregated counts CSV download should have {int} rows', async function (this: CustomWorld, expected: number) {
  assert.equal((await csvRows(this)).rows.length, expected);
});

Then('the aggregated counts CSV download should have at most {int} rows', async function (this: CustomWorld, max: number) {
  const { rows } = await csvRows(this);
  assert.ok(rows.length > 0 && rows.length <= max, `expected 1-${max} rows, got ${rows.length}`);
});

// Empty results are a 0-byte file: no header row either.
Then('the aggregated counts CSV download should be completely empty', async function (this: CustomWorld) {
  assert.ok(this.contentType?.includes('text/csv'), `expected content-type text/csv, got "${this.contentType}"`);
  assert.equal(await this.response?.text(), '');
});

const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const INTERVAL = /^(\d{2}):(\d{2})-(\d{2}):(\d{2})$/;

Then('every aggregated counts CSV row should be well-formed for sid {string}', async function (this: CustomWorld, sid: string) {
  const { rows, col } = await nonEmptyRows(this);
  for (const row of rows) {
    const label = row.join(',');
    assert.equal(col('sid')(row), sid, label);
    assert.match(col('count')(row), /^[1-9]\d*$/, `count in ${label}`);
    assert.ok(col('class')(row).length > 0, `class in ${label}`);
    assert.ok(col('movement_type')(row).length > 0, `movement_type in ${label}`);
    // movement is approach-lane-movement_type, or approach-movement_type when there is no lane.
    const expectedMovement = [col('approach')(row), col('lane')(row), col('movement_type')(row)].filter(Boolean).join('-');
    assert.equal(col('movement')(row), expectedMovement, `movement in ${label}`);
    const date = col('date')(row);
    assert.match(date, /^\d{4}-\d{2}-\d{2}$/, `date in ${label}`);
    assert.equal(col('day_of_the_week')(row), WEEKDAYS[new Date(`${date}T00:00:00Z`).getUTCDay()], `day_of_the_week in ${label}`);
    assert.match(col('time_interval')(row), INTERVAL, `time_interval in ${label}`);
  }
});

Then('every aggregated counts CSV row should have {string} equal to {string}', async function (this: CustomWorld, column: string, expected: string) {
  const { rows, col } = await nonEmptyRows(this);
  for (const row of rows) assert.equal(col(column)(row), resolveTestData(expected), row.join(','));
});

Then('every aggregated counts CSV row should have {string} in {string}', async function (this: CustomWorld, column: string, allowed: string) {
  const values = allowed.split(',').map((v) => v.trim());
  const { rows, col } = await nonEmptyRows(this);
  for (const row of rows) assert.ok(values.includes(col(column)(row)), `expected ${column} in [${allowed}], got ${col(column)(row)}`);
});

Then('every aggregated counts CSV time_interval should span {int} minutes', async function (this: CustomWorld, minutes: number) {
  const { rows, col } = await nonEmptyRows(this);
  for (const row of rows) {
    const match = INTERVAL.exec(col('time_interval')(row));
    assert.ok(match, `bad time_interval ${col('time_interval')(row)}`);
    const [, sh, sm, eh, em] = match.map(Number);
    assert.equal((eh * 60 + em - (sh * 60 + sm) + 1440) % 1440, minutes, `interval ${match[0]}`);
    assert.equal((sh * 60 + sm) % minutes, 0, `interval ${match[0]} isn't aligned to ${minutes} minutes`);
  }
});

Then('every aggregated counts CSV row should be labelled {string} {string} {string}', async function (this: CustomWorld, date: string, day: string, interval: string) {
  const { rows, col } = await nonEmptyRows(this);
  for (const row of rows) {
    assert.deepEqual([col('date')(row), col('day_of_the_week')(row), col('time_interval')(row)], [resolveTestData(date), day, interval], row.join(','));
  }
});

Then('the aggregated counts CSV rows should be ordered oldest first', async function (this: CustomWorld) {
  const { rows, col } = await nonEmptyRows(this);
  const keys = rows.map((row) => `${col('date')(row)} ${col('time_interval')(row)}`);
  for (let i = 1; i < keys.length; i++) assert.ok(keys[i - 1] <= keys[i], `${keys[i - 1]} came before ${keys[i]}`);
});

Then('the aggregated counts CSV rows should match the remembered ones', async function (this: CustomWorld) {
  assert.deepEqual((await nonEmptyRows(this)).rows, this.storedResponses.aggregatedCountsRows);
});

// Re-aggregating into longer intervals must keep the same total per class and movement.
Then('the aggregated counts totals per class and movement should match the remembered rows', async function (this: CustomWorld) {
  const { header, rows } = await nonEmptyRows(this);
  const totals = (source: string[][]) => {
    const sums = new Map<string, number>();
    for (const row of source) {
      const key = `${row[header.indexOf('class')]} ${row[header.indexOf('movement')]}`;
      sums.set(key, (sums.get(key) ?? 0) + Number(row[header.indexOf('count')]));
    }
    return Object.fromEntries([...sums].sort());
  };
  assert.deepEqual(totals(rows), totals(this.storedResponses.aggregatedCountsRows as string[][]));
});
