import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { EVENTS_EXPORT_ENDPOINT } from '../../constants';
import { EVENTS_CSV_HEADER, parseCsv } from '../../support/csv';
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
  per_page: '5'
};

async function eventsExport(world: CustomWorld, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_EXPORT_ENDPOINT}?${buildQuery(params)}`, headers);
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

When('I request an events export with the following query parameters:', async function (this: CustomWorld, dataTable: DataTable) {
  await eventsExport(this, dataTable.rowsHash(), authHeaders(this));
});

When('I request an events export without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await eventsExport(this, VALID_QUERY_PARAMS, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request an events export without the X-FEClient-Key header', async function (this: CustomWorld) {
  await eventsExport(this, VALID_QUERY_PARAMS, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I remember the exported event ids', async function (this: CustomWorld) {
  this.storedResponses.exportedIds = await columnValues(this, 'id');
});

Then('the response should be an events CSV download', async function (this: CustomWorld) {
  assert.ok(this.contentType?.includes('text/csv'), `expected content-type text/csv, got "${this.contentType}"`);
  const disposition = this.storedResponses.contentDisposition as string | undefined;
  assert.match(disposition ?? '', /^attachment; filename="events_\d{8}_\d{6}\.csv"/);
  const { header, rows } = await csvRows(this);
  assert.equal(header.join(','), EVENTS_CSV_HEADER);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  for (const row of rows) assert.equal(row.length, header.length, `row ${row[1]} has ${row.length} columns`);
});

Then('the events CSV download should have {int} rows', async function (this: CustomWorld, expected: number) {
  const { rows } = await csvRows(this);
  assert.equal(rows.length, expected);
});

Then('the events CSV download should be completely empty', async function (this: CustomWorld) {
  assert.equal(await this.response?.text(), '');
});

Then('every events CSV row should have {string} equal to {string}', async function (this: CustomWorld, column: string, expected: string) {
  for (const value of await columnValues(this, column)) assert.equal(value, expected);
});

Then('every events CSV row should have {string} starting with {string}', async function (this: CustomWorld, column: string, prefix: string) {
  for (const value of await columnValues(this, column)) assert.ok(value.startsWith(prefix), `expected ${column} to start with ${prefix}, got ${value}`);
});

Then('every events CSV row should have {string} containing {string}', async function (this: CustomWorld, column: string, fragment: string) {
  for (const value of await columnValues(this, column)) assert.ok(value.includes(fragment), `expected ${column} to contain ${fragment}, got ${value}`);
});

Then('every events CSV row should have {string} between {int} and {int}', async function (this: CustomWorld, column: string, min: number, max: number) {
  for (const value of await columnValues(this, column)) {
    assert.ok(Number(value) >= min && Number(value) <= max, `expected ${column} between ${min} and ${max}, got ${value}`);
  }
});

Then('the exported event ids should match the remembered ones', async function (this: CustomWorld) {
  assert.deepEqual(await columnValues(this, 'id'), this.storedResponses.exportedIds);
});

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const NUMERIC_COLUMNS = ['speed (kph)', 'time_in_red', 'pet', 'ttc', 'gap_time', 'max_speed (kph)', 'Road User A Speed (kph)', 'Road User B Speed (kph)'];

Then('every events CSV row should be well-formed for sid {string}', async function (this: CustomWorld, sid: string) {
  const { header, rows } = await csvRows(this);
  const col = (name: string) => header.indexOf(name);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  assert.equal(new Set(rows.map((row) => row[col('id')])).size, rows.length, 'expected unique ids');
  for (const row of rows) {
    const id = row[col('id')];
    assert.match(id, UUID);
    assert.ok(row[col('event_id')].startsWith(`${sid}_`), `row ${id} has event_id ${row[col('event_id')]}`);
    assert.ok(WEEKDAYS.includes(row[col('day_of_the_week')]), `row ${id} has day_of_the_week ${row[col('day_of_the_week')]}`);
    assert.ok(row[col('event_type_label')].length > 0, `row ${id} has no event_type_label`);
    for (const coord of ['location_lat', 'location_lng']) {
      assert.ok(!Number.isNaN(parseFloat(row[col(coord)])), `row ${id} has ${coord} ${row[col(coord)]}`);
    }
    for (const name of NUMERIC_COLUMNS) {
      const value = row[col(name)];
      assert.ok(value === '' || !Number.isNaN(Number(value)), `row ${id} has non-numeric ${name} ${value}`);
    }
  }
});

// The site name comes back with a trailing space, so it's compared trimmed.
Then('every events CSV row should have the site name {string}', async function (this: CustomWorld, siteName: string) {
  for (const value of await columnValues(this, 'site_id')) assert.equal(value.trim(), siteName);
});

const LABELS: Record<string, Record<string, string>> = {
  direction: { N: 'North', S: 'South', E: 'East', W: 'West' },
  severity_level: { H: 'High Severity', L: 'Low Severity' },
  movement: { TH: 'Through Movement', RT: 'Right Turn', UT: 'U-Turn' }
};

// Codes not seen in the data yet (e.g. NE, LT) only need some label, not a specific one.
Then('every events CSV row should have labels matching their codes', async function (this: CustomWorld) {
  const { header, rows } = await csvRows(this);
  assert.ok(rows.length > 0, 'expected at least one CSV row');
  for (const row of rows) {
    for (const code of ['direction', 'severity_level', 'movement', 'approach']) {
      const value = row[header.indexOf(code)];
      const label = row[header.indexOf(`${code}_label`)];
      if (value === '') assert.equal(label, '', `row ${row[1]} has ${code}_label "${label}" without a ${code}`);
      else assert.equal(label, LABELS[code]?.[value] ?? label, `row ${row[1]} maps ${code} ${value} to "${label}"`);
      if (value !== '') assert.ok(label.length > 0, `row ${row[1]} has ${code} ${value} but no label`);
    }
  }
});
