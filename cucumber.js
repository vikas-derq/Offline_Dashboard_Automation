const base = {
  require: ['support/env.ts', 'step-definitions/**/*.ts', 'support/*.ts'],
  publishQuiet: true,
  requireModule: ['ts-node/register'],
  format: ['progress', 'html:reports/report.html', 'json:reports/cucumber.json']
};

// Scenarios tagged with these assert correct behavior that the backend doesn't deliver yet.
// They're skipped by default; run them with `npx cucumber-js -p known-bugs`.
const KNOWN_BUG_TAGS = ['@export-job-bug', '@counts-export-bug', '@events-export-bug', '@events-dowwise-bug', '@events-timewise-bug', '@events-speedwise-bug', '@average-speeds-bug', '@occupancies-bug'];

module.exports = {
  default: {
    ...base,
    tags: KNOWN_BUG_TAGS.map((tag) => `not ${tag}`).join(' and ')
  },
  'known-bugs': {
    ...base,
    tags: KNOWN_BUG_TAGS.join(' or ')
  }
};
