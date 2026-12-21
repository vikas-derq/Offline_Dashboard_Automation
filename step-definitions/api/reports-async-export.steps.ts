import { DataTable, Then, When } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { AGGREGATED_COUNTS_EXPORT_ENDPOINT, COUNTS_EXPORT_ENDPOINT, EVENTS_EXPORT_ENDPOINT } from '../../constants';
import { AGGREGATED_COUNTS_CSV_HEADER, COUNTS_CSV_HEADER, EVENTS_CSV_HEADER, parseCsv } from '../../support/csv';
import { ENV_CONFIG } from '../../support/env';
import { resolveTestData } from '../../support/testData';
import { CustomWorld } from '../../support/world';

interface ExportKind {
  endpoint: string;
  acceptedMessage: string;
  csvHeader: string;
  defaultParams: Record<string, string>;
}

const EXPORT_KINDS: Record<string, ExportKind> = {
  events: {
    endpoint: EVENTS_EXPORT_ENDPOINT,
    acceptedMessage: 'Events export processing started',
    csvHeader: EVENTS_CSV_HEADER,
    defaultParams: { sid: 'site-247', per_page: '5' }
  },
  'aggregated counts': {
    endpoint: AGGREGATED_COUNTS_EXPORT_ENDPOINT,
    acceptedMessage: 'Aggregated counts export processing started',
    csvHeader: AGGREGATED_COUNTS_CSV_HEADER,
    defaultParams: { sid: 'site-247', 'timestamp[start]': '{{START}}Z', 'timestamp[end]': '{{END}}Z', per_page: '5' }
  },
  counts: {
    endpoint: COUNTS_EXPORT_ENDPOINT,
    acceptedMessage: 'Counts export processing started',
    csvHeader: COUNTS_CSV_HEADER,
    defaultParams: { sid: 'site-247', 'timestamp[start]': '{{START}}Z', 'timestamp[end]': '{{END}}Z', per_page: '5' }
  }
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const IN_PROGRESS = ['pending', 'processing'];
const JOB_STATUSES = ['pending', 'processing', 'completed', 'failed'];

interface ExportJob {
  kind: ExportKind;
  id: string;
  statusUrl: string;
}

interface ExportStatus {
  id?: string;
  status?: string;
  file_url?: string | null;
  error?: string | null;
}

function kindOf(name: string): ExportKind {
  const kind = EXPORT_KINDS[name];
  assert.ok(kind, `unknown export kind "${name}"`);
  return kind;
}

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

function storeResponse(world: CustomWorld, status: number, text: string): void {
  world.response = { status: () => status, json: () => Promise.resolve(text ? JSON.parse(text) : null), text: () => Promise.resolve(text) };
}

async function startExport(world: CustomWorld, kind: ExportKind, params: Record<string, string>, headers: Record<string, string>): Promise<void> {
  const response = await world.api.post(ENV_CONFIG.altApiUrl, `${kind.endpoint}/async?${buildQuery(params)}`, undefined, headers);
  const text = await response.text();
  storeResponse(world, response.status(), text);
  if (response.status() === 202) {
    const body = JSON.parse(text) as { id: string; status_url: string };
    world.storedResponses.exportJob = { kind, id: body.id, statusUrl: body.status_url } satisfies ExportJob;
  }
}

async function getStatus(world: CustomWorld, url: string, headers: Record<string, string>): Promise<{ status: number; text: string }> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, url, headers);
  return { status: response.status(), text: await response.text() };
}

function startedJob(world: CustomWorld): ExportJob {
  const job = world.storedResponses.exportJob as ExportJob | undefined;
  assert.ok(job, 'expected an export job to have been started');
  return job;
}

When('I start an async {string} export with the following query parameters:', async function (this: CustomWorld, kind: string, dataTable: DataTable) {
  await startExport(this, kindOf(kind), dataTable.rowsHash(), authHeaders(this));
});

When('I start an async {string} export', async function (this: CustomWorld, kind: string) {
  await startExport(this, kindOf(kind), kindOf(kind).defaultParams, authHeaders(this));
});

When('I start an async {string} export without the X-Customer-API-Key header', async function (this: CustomWorld, kind: string) {
  await startExport(this, kindOf(kind), kindOf(kind).defaultParams, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I start an async {string} export without the X-FEClient-Key header', async function (this: CustomWorld, kind: string) {
  await startExport(this, kindOf(kind), kindOf(kind).defaultParams, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});

When('I request the status of {string} export {string}', async function (this: CustomWorld, kind: string, id: string) {
  const { status, text } = await getStatus(this, `${kindOf(kind).endpoint}/${encodeURIComponent(id)}`, authHeaders(this));
  storeResponse(this, status, text);
});

When('I request the status of the started export', async function (this: CustomWorld) {
  const { status, text } = await getStatus(this, startedJob(this).statusUrl, authHeaders(this));
  storeResponse(this, status, text);
});

When('I wait for the started export to finish', async function (this: CustomWorld) {
  const job = startedJob(this);
  for (let attempt = 0; attempt < 20; attempt++) {
    const { status, text } = await getStatus(this, job.statusUrl, authHeaders(this));
    storeResponse(this, status, text);
    if (status !== 200 || !IN_PROGRESS.includes((JSON.parse(text) as ExportStatus).status ?? '')) return;
    await new Promise((resolve) => setTimeout(resolve, 1500));
  }
  assert.fail('export did not finish within 30 seconds');
});

Then('the {string} export job should be accepted', async function (this: CustomWorld, kind: string) {
  const body = (await this.response?.json()) as { message?: string; id?: string; status?: string; status_url?: string };
  assert.equal(body.message, kindOf(kind).acceptedMessage);
  assert.match(body.id ?? '', UUID);
  assert.equal(body.status, 'pending');
  assert.ok(body.status_url?.endsWith(`/api${kindOf(kind).endpoint}/${body.id}`), `unexpected status_url ${body.status_url}`);
});

Then('the status should describe the started export job', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as ExportStatus;
  assert.equal(body.id, startedJob(this).id);
  assert.ok(JOB_STATUSES.includes(body.status ?? ''), `unexpected status ${body.status}`);
  assert.ok('file_url' in body, 'expected a file_url key');
  assert.ok('error' in body, 'expected an error key');
});

async function requestStartedJobStatus(world: CustomWorld, path: string, headers: Record<string, string>): Promise<void> {
  const { status, text } = await getStatus(world, path, headers);
  storeResponse(world, status, text);
}

When('I request the status of the started export from the {string} export endpoint', async function (this: CustomWorld, kind: string) {
  await requestStartedJobStatus(this, `${kindOf(kind).endpoint}/${startedJob(this).id}`, authHeaders(this));
});

When('I request the status of the started export using an uppercase id', async function (this: CustomWorld) {
  const job = startedJob(this);
  await requestStartedJobStatus(this, `${job.kind.endpoint}/${job.id.toUpperCase()}`, authHeaders(this));
});

When('I request the status of the started export without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await requestStartedJobStatus(this, startedJob(this).statusUrl, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request the status of the started export with an invalid X-Customer-API-Key header', async function (this: CustomWorld) {
  await requestStartedJobStatus(this, startedJob(this).statusUrl, { ...authHeaders(this), 'X-Customer-API-Key': 'invalid-api-key' });
});

When('I request the status of the started export without the X-FEClient-Key header', async function (this: CustomWorld) {
  const { 'X-FEClient-Key': _omitted, ...headers } = authHeaders(this);
  await requestStartedJobStatus(this, startedJob(this).statusUrl, headers);
});

Then('the export status should have exactly the fields id, status, file_url and error', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as Record<string, unknown>;
  assert.deepEqual(Object.keys(body).sort(), ['error', 'file_url', 'id', 'status']);
  assert.ok(body.file_url === null || typeof body.file_url === 'string', `unexpected file_url ${String(body.file_url)}`);
  assert.ok(body.error === null || typeof body.error === 'string', `unexpected error ${String(body.error)}`);
});

// A finished job is either completed without an error, or failed with an error and no file.
Then('the export status should be finished and consistent', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as ExportStatus;
  assert.equal(body.id, startedJob(this).id);
  assert.ok(['completed', 'failed'].includes(body.status ?? ''), `expected a finished status, got ${body.status}`);
  if (body.status === 'completed') assert.equal(body.error, null);
  else {
    assert.ok(typeof body.error === 'string' && body.error.length > 0, 'expected a failed export to have an error');
    assert.equal(body.file_url, null);
  }
});

// file_url is a signed link that is regenerated on every request, so only its presence is compared.
function comparableStatus(body: ExportStatus): Record<string, unknown> {
  return { id: body.id, status: body.status, error: body.error, hasFile: Boolean(body.file_url) };
}

Then('the response body should match the remembered export status', async function (this: CustomWorld) {
  assert.deepEqual(comparableStatus((await this.response?.json()) as ExportStatus), comparableStatus(this.storedResponses.exportStatus as ExportStatus));
});

When('I remember the export status', async function (this: CustomWorld) {
  this.storedResponses.exportStatus = await this.response?.json();
});

// Fails intermittently while the backend bug is open: some jobs end "failed" with
// "undefined method 'attachment_reflections' for nil", others "completed" with no file_url.
async function completedExportRows(world: CustomWorld): Promise<{ header: string[]; rows: string[][] }> {
  const body = (await world.response?.json()) as ExportStatus;
  assert.equal(body.status, 'completed', `export ended "${body.status}" with error: ${body.error}`);
  assert.equal(body.error, null);
  assert.ok(body.file_url, 'expected a completed export to have a file_url');
  const download = await fetch(body.file_url);
  assert.equal(download.status, 200);
  assert.ok(download.headers.get('content-type')?.includes('text/csv'), `unexpected content-type ${download.headers.get('content-type')}`);
  const [header, ...rows] = parseCsv(await download.text());
  assert.equal(header?.join(','), startedJob(world).kind.csvHeader);
  world.storedResponses.exportedRows = { header, rows };
  return { header, rows };
}

Then('the export should complete with a CSV file of {int} rows', async function (this: CustomWorld, rowCount: number) {
  const { rows } = await completedExportRows(this);
  assert.equal(rows.length, rowCount);
});

// per_page limits the source records read before aggregation, so with intervals longer than
// the 5-minute source data the file has fewer rows than per_page.
Then('the export should complete with a CSV file of at most {int} rows', async function (this: CustomWorld, maxRows: number) {
  const { rows } = await completedExportRows(this);
  assert.ok(rows.length > 0 && rows.length <= maxRows, `expected 1-${maxRows} rows, got ${rows.length}`);
});

Then('every exported row should have {string} equal to {string}', function (this: CustomWorld, column: string, expected: string) {
  const { header, rows } = this.storedResponses.exportedRows as { header: string[]; rows: string[][] };
  const index = header.indexOf(column);
  assert.ok(index >= 0, `expected CSV column "${column}"`);
  for (const row of rows) assert.equal(row[index], expected);
});

Then('every exported row should have {string} starting with {string}', function (this: CustomWorld, column: string, prefix: string) {
  const { header, rows } = this.storedResponses.exportedRows as { header: string[]; rows: string[][] };
  const index = header.indexOf(column);
  assert.ok(index >= 0, `expected CSV column "${column}"`);
  for (const row of rows) assert.ok(row[index].startsWith(prefix), `expected ${column} to start with ${prefix}, got ${row[index]}`);
});

Then('every exported time_interval should span {int} minutes', function (this: CustomWorld, minutes: number) {
  const { header, rows } = this.storedResponses.exportedRows as { header: string[]; rows: string[][] };
  const toMinutes = (hhmm: string) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3, 5));
  for (const row of rows) {
    const [start, end] = row[header.indexOf('time_interval')].split('-');
    assert.equal(((toMinutes(end) - toMinutes(start)) + 1440) % 1440, minutes, `interval ${start}-${end}`);
  }
});
