export const FEATURE_PREFIX_FIELD = 'example';
export const CUSTOMER_LOGIN_ENDPOINT = '/v1/customer/login';
export const CUSTOMER_LOGOUT_ENDPOINT = '/v1/customer/logout';
export const CUSTOMER_CHANGE_PASSWORD_ENDPOINT = '/v1/customer/change_password';
export const CLASSWISE_COUNTS_ENDPOINT = '/v1/reports/counts/classwise';
export const TIMEWISE_COUNTS_ENDPOINT = '/v1/reports/counts/timewise';
export const DAYWISE_COUNTS_ENDPOINT = '/v1/reports/counts/daywise';
export const ZONEWISE_COUNTS_ENDPOINT = '/v1/reports/counts/zonewise';
export const CPU_HEALTH_SUMMARY_ENDPOINT = '/v1/reports/health/cpu_health_summary';
export const PHF_COUNTS_ENDPOINT = '/v1/reports/counts/phf';
export const DOWWISE_COUNTS_ENDPOINT = '/v1/reports/counts/dowwise';
export const TMC_COUNTS_ENDPOINT = '/v1/reports/counts/tmc';
export const SPEED_DOWWISE_ENDPOINT = '/v1/reports/speeds/dowwise';
export const SPEED_ZONEWISE_ENDPOINT = '/v1/reports/speeds/zonewise';
export const SPEED_BASIC_ENDPOINT = '/v1/reports/speeds/basic';
export const SYSTEM_DOWNTIME_ENDPOINT = '/v1/reports/system_downtime';
export const EVENTS_SUMMARY_ENDPOINT = '/v1/reports/events_summary';
export const EVENTS_GROUPED_ENDPOINT = '/v1/reports/events_grouped';
export const EVENT_COUNTS_ENDPOINT = '/v1/reports/event_counts';
export const EVENT_COUNTS_GROUPED_ENDPOINT = '/v1/reports/event_counts_grouped';
export const REPORTS_EXPORT_ENDPOINT = '/v1/reports/export';
export const EVENTS_REPORT_ENDPOINT = '/v1/reports/events';
export const EVENTS_EXPORT_ENDPOINT = '/v1/reports/events_export';
export const AGGREGATED_COUNTS_EXPORT_ENDPOINT = '/v1/reports/aggregated_counts_export';
export const COUNTS_EXPORT_ENDPOINT = '/v1/reports/counts_export';
export const EVENTS_DOWWISE_ENDPOINT = '/v1/reports/events/dowwise';
export const EVENTS_TIMEWISE_ENDPOINT = '/v1/reports/events/timewise';
export const EVENTS_SPEEDWISE_ENDPOINT = '/v1/reports/events/speedwise';
export const AVERAGE_SPEEDS_MOVEMENTWISE_ENDPOINT = '/v1/reports/average_speeds/movementwise';
export const AVERAGE_SPEEDS_DOWWISE_ENDPOINT = '/v1/reports/average_speeds/dowwise';
export const OCCUPANCIES_ENDPOINT = '/v1/reports/occupancies';

export function getBaseUrlByFeature(_featureName?: string): string {
  return process.env.BASE_API_URL || '';
}
