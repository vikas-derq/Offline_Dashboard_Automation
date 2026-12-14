import { ENV_CONFIG } from './env';

function nextDay(isoDate: string): string {
  const date = new Date(`${isoDate}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() + 1);
  return date.toISOString().slice(0, 10);
}

const TOKENS: Record<string, string> = {
  START: `${ENV_CONFIG.testDataStartDate}T00:00:00`,
  END: `${ENV_CONFIG.testDataEndDate}T23:59:59`,
  DAY: ENV_CONFIG.testDataDay,
  NEXT_DAY: ENV_CONFIG.testDataDay ? nextDay(ENV_CONFIG.testDataDay) : ''
};

export function resolveTestData(value: string): string {
  return value.replace(/\{\{(START|END|DAY|NEXT_DAY)\}\}/g, (_match, token: string) => TOKENS[token]);
}
