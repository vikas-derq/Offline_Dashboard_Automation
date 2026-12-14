import { When } from '@cucumber/cucumber';
import { EVENTS_EXPORT_ENDPOINT } from '../../constants';
import { ENV_CONFIG } from '../../support/env';
import { CustomWorld } from '../../support/world';

const UNKNOWN_EXPORT_ID = '3fa85f64-5717-4562-b3fc-2c963f66afa6';

function authHeaders(world: CustomWorld): Record<string, string> {
  return {
    Accept: 'application/json',
    'X-FEClient-Key': ENV_CONFIG.feClientKey,
    ...(world.customerApiKey ? { 'X-Customer-API-Key': world.customerApiKey } : {})
  };
}

async function exportStatus(world: CustomWorld, id: string, headers: Record<string, string>): Promise<void> {
  const response = await world.api.get(ENV_CONFIG.altApiUrl, `${EVENTS_EXPORT_ENDPOINT}/${encodeURIComponent(id)}`, headers);
  const text = await response.text();
  const json = text ? JSON.parse(text) : null;
  world.response = { status: () => response.status(), json: () => Promise.resolve(json), text: () => Promise.resolve(text) };
}

When('I request the status of export {string}', async function (this: CustomWorld, id: string) {
  await exportStatus(this, id, authHeaders(this));
});

When('I request an export status without the X-Customer-API-Key header', async function (this: CustomWorld) {
  await exportStatus(this, UNKNOWN_EXPORT_ID, { Accept: 'application/json', 'X-FEClient-Key': ENV_CONFIG.feClientKey });
});

When('I request an export status without the X-FEClient-Key header', async function (this: CustomWorld) {
  await exportStatus(this, UNKNOWN_EXPORT_ID, { Accept: 'application/json', ...(this.customerApiKey ? { 'X-Customer-API-Key': this.customerApiKey } : {}) });
});
