@api
Feature: Events time-of-day averages API
  As an API automation engineer
  I want to verify GET /api/v1/reports/events/timewise
  So that health-aware event averages grouped by time-of-day bucket and event type are validated

  # time_index is the bucket of the day: 0 to (1440 / time_interval) - 1, so 0-23 for 60-minute
  # buckets. event_type[] takes comma-separated values.

  Scenario: Valid request returns averages per hourly bucket and event type
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 200
    And the response body should contain event timewise averages for 60-minute buckets
    And the event timewise averages should cover every bucket of the day for each event type
    And some event timewise averages should be above zero
    And the response body's meta.grouping.timezone should be "utc"

  Scenario Outline: time_interval <minutes> splits the day into <buckets> buckets
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | <minutes>    |
    Then the response status should be 200
    And the response body should contain event timewise averages for <minutes>-minute buckets
    And the event timewise averages should cover every bucket of the day for each event type

    Examples:
      | minutes | buckets |
      | 5       | 288     |
      | 15      | 96      |
      | 30      | 48      |
      | 60      | 24      |

  Scenario Outline: <minutes>-minute averages add up to the hourly averages
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the event timewise averages
    And I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | <minutes>    |
    Then the response status should be 200
    And the event timewise averages should add up to the remembered coarser buckets

    Examples:
      | minutes |
      | 5       |
      | 15      |
      | 30      |

  # Over a single day, the hourly averages per event type add up to that day's
  # /events/dowwise average (TEST_DATA_DAY 2026-10-03 is a Saturday, day of week 6).
  Scenario: A day's timewise averages add up to the dowwise average for that day
    When I request event timewise averages with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T23:59:59Z     |
      | time_interval     | 60                    |
    And I remember the event timewise averages
    And I request event dowwise averages with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T23:59:59Z     |
    Then the response status should be 200
    And the remembered event timewise averages should add up to the day of week 6 averages

  Scenario: Without event_type the site's visible event types are reported
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 200
    And the event timewise averages should cover the event types "0,2,3,4,5,6,7,8,9"

  Scenario Outline: Filtering by event_type <types> reports only those types
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | event_type[]      | <types>      |
    Then the response status should be 200
    And the response body should contain event timewise averages for 60-minute buckets
    And the event timewise averages should cover the event types "<types>"
    And the event timewise averages should cover every bucket of the day for each event type

    Examples:
      | types   |
      | 0       |
      | 2,5     |
      | 0,7,9   |

  # New York is UTC-4 in October, so the UTC 00:00 bucket becomes the 20:00 bucket.
  Scenario: timezone shifts the averages into local time buckets
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the event timewise averages
    And I request event timewise averages with the following query parameters:
      | sid               | site-247           |
      | timestamp[start]  | {{START}}Z         |
      | timestamp[end]    | {{END}}Z           |
      | time_interval     | 60                 |
      | timezone          | America/New_York   |
    Then the response status should be 200
    And the response body's meta.grouping.timezone should be "America/New_York"
    And the event timewise averages should equal the remembered ones shifted by -4 hours

  # Note: the doc only lists full date-time formats, but plain dates are accepted too.
  Scenario: Date-only timestamps are accepted
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{DAY}}      |
      | timestamp[end]    | {{NEXT_DAY}} |
      | time_interval     | 60           |
    Then the response status should be 200
    And the response body should contain event timewise averages for 60-minute buckets

  Scenario Outline: <case> returns no averages
    When I request event timewise averages with the following query parameters:
      | sid               | <sid>    |
      | timestamp[start]  | <start>  |
      | timestamp[end]    | <end>    |
      | time_interval     | 60       |
    Then the response status should be 200
    And the response body should contain no event timewise averages

    Examples:
      | case                         | sid       | start                  | end                    |
      | An unknown sid               | site-999  | {{START}}Z             | {{END}}Z               |
      | A start after the end        | site-247  | {{END}}Z               | {{START}}Z             |
      | A range with no stored data  | site-247  | 2026-01-01T00:00:00Z   | 2026-01-05T23:59:59Z   |

  Scenario Outline: A request without <missing> is rejected
    When I request event timewise averages with the following query parameters:
      | <key1>  | <value1>  |
      | <key2>  | <value2>  |
      | <key3>  | <value3>  |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | missing           | key1              | value1      | key2              | value2      | key3              | value3     | error                                         |
      | time_interval     | sid               | site-247    | timestamp[start]  | {{START}}Z  | timestamp[end]    | {{END}}Z   | Missing required grouping options: time_interval |
      | sid               | time_interval     | 60          | timestamp[start]  | {{START}}Z  | timestamp[end]    | {{END}}Z   | Missing required filters: sid                 |
      | timestamp[start]  | sid               | site-247    | time_interval     | 60          | timestamp[end]    | {{END}}Z   | timestamp must have a start value             |
      | timestamp[end]    | sid               | site-247    | time_interval     | 60          | timestamp[start]  | {{START}}Z | timestamp must have an end value              |

  Scenario Outline: An unsupported time_interval <value> is rejected
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | <value>      |
    Then the response status should be 422
    And the response body should contain the error "Invalid grouping option: time_interval. Allowed: 5, 15, 30, 60. Got: <value>"

    Examples:
      | value |
      | 7     |
      | 0     |
      | 120   |

  Scenario Outline: An unsupported event_type <types> is rejected
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | event_type[]      | <types>      |
    Then the response status should be 422
    And the response body should contain the error "You have specified unsupported event types for this site: Event Type <rejected>"

    Examples:
      | types   | rejected |
      | 1       | 1        |
      | 99      | 99       |
      | 2,99    | 99       |

  Scenario: An invalid timezone is rejected
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | timezone          | Not/AZone    |
    Then the response status should be 422
    And the response body should contain the error "Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC)"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request event timewise averages without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request event timewise averages without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: an invalid timestamp isn't validated; the request returns 200 with no data.
  @events-timewise-bug
  Scenario Outline: An invalid timestamp[<field>] is rejected
    When I request event timewise averages with the following query parameters:
      | sid               | site-247   |
      | timestamp[start]  | <start>    |
      | timestamp[end]    | <end>      |
      | time_interval     | 60         |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | field  | start        | end          |
      | start  | not-a-date   | {{END}}Z     |
      | end    | {{START}}Z   | not-a-date   |

  # Bug: a non-numeric event_type is read as type 0 and returns event type 0 with every
  # average at 0 - wrong data.
  @events-timewise-bug
  Scenario: A non-numeric event_type is rejected
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | event_type[]      | abc          |
    Then the response status should be 422
    And the response body should contain an error message

  # Bug: a non-numeric time_interval is rejected, but the message reports it as 0
  # ("Got: 0") instead of the value sent.
  @events-timewise-bug
  Scenario: A non-numeric time_interval is reported as sent
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | abc          |
    Then the response status should be 422
    And the response body should contain the error "Invalid grouping option: time_interval. Allowed: 5, 15, 30, 60. Got: abc"

  # Bug: a fractional time_interval is truncated (60.5 is treated as 60) instead of rejected.
  @events-timewise-bug
  Scenario: A fractional time_interval is rejected
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60.5         |
    Then the response status should be 422
    And the response body should contain an error message
