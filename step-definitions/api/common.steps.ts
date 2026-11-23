import { Then } from '@cucumber/cucumber';
import assert from 'node:assert/strict';
import { CustomWorld } from '../../support/world';

Then('the response status should be {int}', function (this: CustomWorld, expectedStatus: number) {
  assert.equal(this.response?.status(), expectedStatus);
});

Then('the response body should be a non-empty array', async function (this: CustomWorld) {
  const body = await this.response?.json();
  assert.ok(Array.isArray(body) && body.length > 0);
});

Then('the response body\'s meta.grouping.timezone should be {string}', async function (this: CustomWorld, timezone: string) {
  const body = (await this.response?.json()) as { meta?: { grouping?: { timezone?: string } } };
  assert.equal(body?.meta?.grouping?.timezone, timezone);
});

Then('every entry should have a zero aggregation value', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as { data?: { aggregation_value?: number }[] };
  assert.ok(Array.isArray(body?.data) && body.data.length > 0, 'expected "data" to be a non-empty array');
  for (const entry of body.data) {
    assert.equal(entry.aggregation_value, 0);
  }
});

Then('the response body should contain an error message', async function (this: CustomWorld) {
  const body = (await this.response?.json()) as { error?: string };
  assert.equal(typeof body?.error, 'string');
  assert.ok(body.error!.length > 0, 'expected "error" to be non-empty');
});

Then('the response body\'s meta.pagination.per_page should be {int}', async function (this: CustomWorld, perPage: number) {
  const body = (await this.response?.json()) as { data?: unknown[]; meta?: { pagination?: { per_page?: number } } };
  assert.equal(body?.meta?.pagination?.per_page, perPage);
  assert.ok((body.data?.length ?? 0) <= perPage, 'expected returned entries to not exceed per_page');
});

interface GroupedEntry {
  group_key?: string;
  group_value?: unknown;
  aggregation_type?: string;
  aggregation_value?: unknown;
  aggregation_field?: string | null;
}

interface GroupedBody {
  data?: GroupedEntry[];
  meta?: {
    grouping?: { group_by?: string; aggregation?: string; aggregation_field?: string | null; group_timestamp_field?: string };
  };
}

function isNumericOrNullAggregationValue(value: unknown): boolean {
  if (value === null) return true;
  if (typeof value === 'number') return true;
  if (typeof value === 'string') return !Number.isNaN(Number(value));
  return false;
}

Then('the response body should contain entries grouped by {string}', async function (this: CustomWorld, groupBy: string) {
  const body = (await this.response?.json()) as GroupedBody;
  assert.ok(Array.isArray(body?.data) && body.data.length > 0, 'expected "data" to be a non-empty array');
  assert.equal(body?.meta?.grouping?.group_by, groupBy);
  for (const entry of body.data) {
    assert.equal(entry.group_key, groupBy);
    assert.ok(isNumericOrNullAggregationValue(entry.aggregation_value), 'expected "aggregation_value" to be numeric, a numeric string, or null');
  }
});

Then('the response body\'s meta.grouping.aggregation should be {string}', async function (this: CustomWorld, aggregation: string) {
  const body = (await this.response?.json()) as GroupedBody;
  assert.equal(body?.meta?.grouping?.aggregation, aggregation);
});

Then('the response body\'s meta.grouping.aggregation_field should be {string}', async function (this: CustomWorld, aggregationField: string) {
  const body = (await this.response?.json()) as GroupedBody;
  assert.equal(body?.meta?.grouping?.aggregation_field, aggregationField);
});

Then('the response body\'s meta.grouping.group_timestamp_field should be {string}', async function (this: CustomWorld, field: string) {
  const body = (await this.response?.json()) as GroupedBody;
  assert.equal(body?.meta?.grouping?.group_timestamp_field, field);
});
