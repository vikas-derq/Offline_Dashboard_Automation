@api
Feature: Events day-of-week averages API
  As an API automation engineer
  I want to verify GET /api/v1/reports/events/dowwise
  So that health-aware event averages grouped by day of week and event type are validated

  # The default test window is TEST_DATA_START_DATE..TEST_DATA_END_DATE (2026-10-01 to 2026-10-05,
  # Thursday to Monday), so in UTC it covers days of week 4, 5, 6, 0 and 1 (0 = Sunday). Update
  # the day lists below if that window changes. event_type[] takes comma-separated values.

  Scenario: Valid request returns averages per day of week and event type
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    Then the response status should be 200
    And the response body should contain event dowwise averages
    And the event dowwise averages should cover the days of week "0,1,4,5,6"
    And the event dowwise averages should have one entry per day of week and event type
    And some event dowwise averages should be above zero
    And the response body's meta.grouping.timezone should be "utc"

  # Note: the doc doesn't say which types are "visible" by default; for site-247 they are every
  # type except 1, which is unsupported there.
  Scenario: Without event_type the site's visible event types are reported
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    Then the response status should be 200
    And the event dowwise averages should cover the event types "0,2,3,4,5,6,7,8,9"

  Scenario Outline: Filtering by event_type <types> reports only those types
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | <types>      |
    Then the response status should be 200
    And the response body should contain event dowwise averages
    And the event dowwise averages should cover the event types "<types>"
    And the event dowwise averages should cover the days of week "0,1,4,5,6"

    Examples:
      | types   |
      | 0       |
      | 2       |
      | 2,5     |
      | 0,7,9   |

  # A one-day window holds a single Saturday, so its averages must equal the Saturday (dow 6)
  # averages of the wider window, which also contains just that one Saturday.
  Scenario: A single day's averages match the same day within a wider range
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event dowwise averages
    And I request event dowwise averages with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T23:59:59Z     |
    Then the response status should be 200
    And the response body should contain event dowwise averages
    And the event dowwise averages should cover the days of week "6"
    And the event dowwise averages for day of week 6 should match the remembered ones

  # In New York time the window starts on Wednesday evening, so Wednesday (3) is added.
  Scenario: timezone moves events into the local day of week
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247           |
      | timestamp[start]  | {{START}}Z         |
      | timestamp[end]    | {{END}}Z           |
      | timezone          | America/New_York   |
    Then the response status should be 200
    And the response body should contain event dowwise averages
    And the event dowwise averages should cover the days of week "0,1,3,4,5,6"
    And the response body's meta.grouping.timezone should be "America/New_York"

  Scenario: Timestamps with a UTC offset are honored
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247                     |
      | timestamp[start]  | {{START}}+04:00              |
      | timestamp[end]    | {{END}}+04:00                |
    Then the response status should be 200
    And the response body should contain event dowwise averages
    And the event dowwise averages should cover the days of week "0,1,3,4,5,6"

  # Note: the doc only lists full date-time formats, but plain dates are accepted too.
  Scenario: Date-only timestamps are accepted
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{DAY}}      |
      | timestamp[end]    | {{NEXT_DAY}} |
    Then the response status should be 200
    And the response body should contain event dowwise averages

  Scenario Outline: <case> returns no averages
    When I request event dowwise averages with the following query parameters:
      | sid               | <sid>    |
      | timestamp[start]  | <start>  |
      | timestamp[end]    | <end>    |
    Then the response status should be 200
    And the response body should contain no event dowwise averages

    Examples:
      | case                         | sid       | start                  | end                    |
      | An unknown sid               | site-999  | {{START}}Z             | {{END}}Z               |
      | A start after the end        | site-247  | {{END}}Z               | {{START}}Z             |
      | A range with no stored data  | site-247  | 2026-01-01T00:00:00Z   | 2026-01-05T23:59:59Z   |

  Scenario Outline: A request without <missing> is rejected
    When I request event dowwise averages with the following query parameters:
      | <key1>  | <value1>  |
      | <key2>  | <value2>  |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | missing          | key1              | value1      | key2              | value2      | error                                 |
      | sid              | timestamp[start]  | {{START}}Z  | timestamp[end]    | {{END}}Z    | Missing required filters: sid         |
      | timestamp[start] | sid               | site-247    | timestamp[end]    | {{END}}Z    | timestamp must have a start value     |
      | timestamp[end]   | sid               | site-247    | timestamp[start]  | {{START}}Z  | timestamp must have an end value      |

  Scenario Outline: An unsupported event_type <types> is rejected
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | <types>      |
    Then the response status should be 422
    And the response body should contain the error "You have specified unsupported event types for this site: Event Type <rejected>"

    Examples:
      | types   | rejected |
      | 1       | 1        |
      | 99      | 99       |
      | -1      | -1       |
      | 2,99    | 99       |

  Scenario: An invalid timezone is rejected
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | timezone          | Not/AZone    |
    Then the response status should be 422
    And the response body should contain the error "Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC)"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request event dowwise averages without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request event dowwise averages without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: an invalid timestamp isn't validated; the request returns 200 with no data.
  @events-dowwise-bug
  Scenario Outline: An invalid timestamp[<field>] is rejected
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247   |
      | timestamp[start]  | <start>    |
      | timestamp[end]    | <end>      |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | field  | start        | end          |
      | start  | not-a-date   | {{END}}Z     |
      | end    | {{START}}Z   | not-a-date   |

  # Bug: a non-numeric event_type is read as type 0, and returns event type 0 with every
  # average at 0 - wrong data, while the real type 0 averages are in the hundreds.
  @events-dowwise-bug
  Scenario: A non-numeric event_type is rejected
    When I request event dowwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | abc          |
    Then the response status should be 422
    And the response body should contain an error message
