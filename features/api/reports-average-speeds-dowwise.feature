@api
Feature: Average speeds by day of week API
  As an API automation engineer
  I want to verify GET /api/v1/reports/average_speeds/dowwise
  So that sample-weighted average vehicle speeds per day of week and time slot are validated

  # The response is always 7 days x (1440 / time_interval) slots, ordered by dow (0 = Sunday)
  # then tIdx. Days with no data in the range stay in the grid as null slots with 0 samples.
  # The default test window (TEST_DATA_START_DATE..TEST_DATA_END_DATE, 2026-10-01 to 2026-10-05)
  # is Thursday to Monday, so in UTC only days 4, 5, 6, 0 and 1 have samples. Update the day
  # lists below if that window changes. zone_id[] and class_type[] take comma-separated values.

  Scenario: Valid request returns a complete 7-day grid of hourly average speeds
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day
    And only the days of week "0,1,4,5,6" should have samples
    And the response body's meta.grouping.speed_unit should be "kph"
    And the response body's meta.grouping.timezone should be "utc"
    And the day-of-week speed meta.grouping.zone_ids should be "24,25,26,27,50,51,134,135,136,137,138,139,140,141"

  Scenario Outline: time_interval <minutes> gives <slots> slots for each of the 7 days
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | <minutes>    |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with <slots> slots per day

    Examples:
      | minutes | slots |
      | 5       | 288   |
      | 15      | 96    |
      | 30      | 48    |
      | 60      | 24    |

  Scenario Outline: <minutes>-minute slots combine into the hourly sample-weighted means
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | <minutes>    |
    And I remember the average speeds by day of week
    And I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 200
    And the day-of-week speed total_samples should match the remembered one
    And the day-of-week speeds should be the sample-weighted means of the remembered ones

    Examples:
      | minutes |
      | 5       |
      | 15      |
      | 30      |

  # Per the doc this uses the same weighted mean as /average_speeds/movementwise: folding the 7
  # days of each slot together gives the intersection-wide speed for that slot.
  Scenario: The days of week combine into the movementwise intersection speeds
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds by day of week
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | intersection   |
    Then the response status should be 200
    And the average speeds should be the sample-weighted means of the remembered days of week per slot

  # The window holds one Saturday (TEST_DATA_DAY 2026-10-03, day 6), so Saturday's slots must
  # equal the intersection speeds for that single day.
  Scenario: A day of week with one date in range matches that day's movementwise speeds
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds by day of week
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T23:59:59Z     |
      | time_interval     | 60                    |
      | group_by          | intersection          |
    Then the response status should be 200
    And the average speeds should equal the remembered day of week 6 speeds

  Scenario Outline: speed_unit <unit> returns the kph speeds converted to mph
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds by day of week
    And I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | speed_unit        | <unit>       |
    Then the response status should be 200
    And the response body's meta.grouping.speed_unit should be "mph"
    And the day-of-week speeds should equal the remembered kph speeds converted to mph

    # Note: speed_unit is case-insensitive.
    Examples:
      | unit |
      | mph  |
      | MPH  |

  # New York is UTC-4 in October: every slot moves back 4 hours, and the first 4 hours of each
  # UTC day land on the previous day - so Wednesday (3) gains samples.
  Scenario: timezone moves slots into local time, across day boundaries
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds by day of week
    And I request average speeds by day of week with the following query parameters:
      | sid               | site-247           |
      | timestamp[start]  | {{START}}Z         |
      | timestamp[end]    | {{END}}Z           |
      | time_interval     | 60                 |
      | timezone          | America/New_York   |
    Then the response status should be 200
    And the response body's meta.grouping.timezone should be "America/New_York"
    And only the days of week "0,1,3,4,5,6" should have samples
    And the day-of-week speeds should equal the remembered ones shifted by -4 hours

  # Per the doc, zones are never split out: zone_id only narrows which zones are averaged.
  Scenario: zone_id narrows the averaged zones without splitting the grid
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds by day of week
    And I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | zone_id[]         | 135,24       |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day
    And the day-of-week speed meta.grouping.zone_ids should be "24,135"
    And the day-of-week speed total_samples should be less than the remembered one

  Scenario Outline: class_type <classes> limits the samples
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds by day of week
    And I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | class_type[]      | <classes>    |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day
    And the day-of-week speed total_samples should be less than the remembered one

    Examples:
      | classes      |
      | bus          |
      | vehicle,bus  |

  # Pedestrians aren't counted in vehicle zones, so every slot is empty but the grid is complete.
  Scenario: A pedestrian class_type returns an empty grid
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | class_type[]      | pedestrian   |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day
    And every day-of-week speed slot should have no samples

  Scenario: A single day in range fills only that day of week
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T23:59:59Z     |
      | time_interval     | 60                    |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day
    And only the days of week "6" should have samples

  Scenario Outline: <case> returns the complete grid with no samples
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247   |
      | timestamp[start]  | <start>    |
      | timestamp[end]    | <end>      |
      | time_interval     | 60         |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day
    And every day-of-week speed slot should have no samples

    Examples:
      | case                         | start                  | end                    |
      | A start after the end        | {{END}}Z               | {{START}}Z             |
      | A range with no stored data  | 2026-01-01T00:00:00Z   | 2026-01-05T23:59:59Z   |

  # Note: the doc only lists full date-time formats, but plain dates are accepted too.
  Scenario: Date-only timestamps are accepted
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{DAY}}        |
      | timestamp[end]    | {{NEXT_DAY}}   |
      | time_interval     | 60             |
    Then the response status should be 200
    And the response body should contain a complete day-of-week speed grid with 24 slots per day

  Scenario Outline: A request without <missing> is rejected
    When I request average speeds by day of week with the following query parameters:
      | <key1>  | <value1>  |
      | <key2>  | <value2>  |
      | <key3>  | <value3>  |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | missing           | key1              | value1      | key2              | value2      | key3              | value3     | error                                            |
      | time_interval     | sid               | site-247    | timestamp[start]  | {{START}}Z  | timestamp[end]    | {{END}}Z   | Missing required grouping options: time_interval |
      | sid               | time_interval     | 60          | timestamp[start]  | {{START}}Z  | timestamp[end]    | {{END}}Z   | Missing required filters: sid                    |
      | timestamp[start]  | sid               | site-247    | time_interval     | 60          | timestamp[end]    | {{END}}Z   | timestamp must have a start value                |
      | timestamp[end]    | sid               | site-247    | time_interval     | 60          | timestamp[start]  | {{START}}Z | timestamp must have an end value                 |

  Scenario Outline: An invalid <param> is rejected
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | <param>           | <value>      |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    # Zone 14 exists on site-247 but is a pedestrian crossing, not a vehicle counting zone.
    Examples:
      | param       | value      | error                                                                                                                |
      | speed_unit  | ms         | Invalid grouping option: speed_unit. Allowed: mph, kph. Got: ms                                                      |
      | timezone    | Not/AZone  | Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC) |
      | zone_id[]   | 99999      | Invalid zone_id: 99999. Not vehicle counting zones on this site                                                      |
      | zone_id[]   | 14         | Invalid zone_id: 14. Not vehicle counting zones on this site                                                         |
      | zone_id[]   | abc        | Invalid zone_id: zone ids must be integers                                                                           |

  Scenario Outline: An unsupported time_interval <value> is rejected
    When I request average speeds by day of week with the following query parameters:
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

  Scenario: An unknown sid is rejected
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-999     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 422
    And the response body should contain the error "Site not found for sid: site-999"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request average speeds by day of week without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request average speeds by day of week without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: an invalid timestamp isn't validated; the request returns 200 with every slot empty.
  @average-speeds-bug
  Scenario Outline: An invalid timestamp[<field>] is rejected
    When I request average speeds by day of week with the following query parameters:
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

  # Bug: an unknown class_type isn't validated; the request returns 200 with every slot empty.
  @average-speeds-bug
  Scenario: An unknown class_type is rejected
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | class_type[]      | airplane     |
    Then the response status should be 422
    And the response body should contain an error message

  # Bug: a non-numeric time_interval is rejected, but the message reports it as 0.
  @average-speeds-bug
  Scenario: A non-numeric time_interval is reported as sent
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | abc          |
    Then the response status should be 422
    And the response body should contain the error "Invalid grouping option: time_interval. Allowed: 5, 15, 30, 60. Got: abc"

  # Bug: a fractional time_interval is truncated (60.5 is treated as 60) instead of rejected.
  @average-speeds-bug
  Scenario: A fractional time_interval is rejected
    When I request average speeds by day of week with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60.5         |
    Then the response status should be 422
    And the response body should contain an error message
