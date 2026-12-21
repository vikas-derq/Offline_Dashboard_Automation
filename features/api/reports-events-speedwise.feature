@api
Feature: Events speed-bucket averages API
  As an API automation engineer
  I want to verify GET /api/v1/reports/events/speedwise
  So that health-aware vehicle event averages grouped by speed bucket and event type are validated

  # speed_buckets "v0,v1,...,vN" gives N+1 buckets: bucket i is [vi, vi+1) and the last one is
  # open-ended. The default is "0,10,15,20,25,40" mph, so 6 buckets. event_type[] takes
  # comma-separated values. On site-247 the vehicle-related event types are 0, 2, 3, 4, 7, 8, 9;
  # 5 and 6 are VRU (pedestrian) types and are rejected.

  Scenario: Valid request returns averages per default speed bucket and vehicle event type
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 6 speed buckets
    And the event speedwise averages should cover the event types "0,2,3,4,7,8,9"
    And some event speedwise averages should be above zero
    And the response body's meta.grouping.speed_unit should be "mph"
    And the response body's meta.grouping.timezone should be "utc"

  Scenario: Passing the documented default thresholds gives the same result as leaving them out
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event speedwise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247          |
      | timestamp[start]  | {{START}}Z        |
      | timestamp[end]    | {{END}}Z          |
      | speed_buckets     | 0,10,15,20,25,40  |
      | speed_unit        | mph               |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 6 speed buckets
    And the event speedwise bucket 0 should equal the remembered bucket 0
    And the event speedwise bucket 5 should equal the remembered bucket 5

  Scenario Outline: speed_buckets "<thresholds>" gives <buckets> buckets with the same totals
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event speedwise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | speed_buckets     | <thresholds>   |
    Then the response status should be 200
    And the response body should contain event speedwise averages for <buckets> speed buckets
    And the event speedwise totals per event type should match the remembered ones

    Examples:
      | thresholds          | buckets |
      | 0,30                | 2       |
      | 0,10,15             | 3       |
      | 0,5,10,20,30,50,70  | 7       |

  # With "0,10,15", buckets 0 and 1 are the default [0,10) and [10,15), and the open-ended
  # bucket 2 holds everything the default splits into buckets 2-5.
  Scenario: Fewer thresholds merge the higher default buckets
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event speedwise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | speed_buckets     | 0,10,15      |
    Then the response status should be 200
    And the event speedwise bucket 0 should equal the remembered bucket 0
    And the event speedwise bucket 1 should equal the remembered bucket 1
    And the event speedwise bucket 2 should equal the remembered buckets 2 to 5 combined

  # Note: the first threshold is a lower bound, so "10,20" leaves out every event under 10 mph
  # (the default's bucket 0) instead of adding a bucket below 10.
  Scenario: Thresholds starting above 0 leave out slower events
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event speedwise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | speed_buckets     | 10,20        |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 2 speed buckets
    And the event speedwise totals per event type should equal the remembered ones without bucket 0

  Scenario: speed_unit kph regroups the same events
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event speedwise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | speed_unit        | kph          |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 6 speed buckets
    And the response body's meta.grouping.speed_unit should be "kph"
    And the event speedwise totals per event type should match the remembered ones

  # Note: speed_unit is case-insensitive and echoed back as sent.
  Scenario: An uppercase speed_unit is accepted
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | speed_unit        | MPH          |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 6 speed buckets
    And the response body's meta.grouping.speed_unit should be "MPH"

  Scenario: timezone is echoed and doesn't change the totals
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    And I remember the event speedwise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247           |
      | timestamp[start]  | {{START}}Z         |
      | timestamp[end]    | {{END}}Z           |
      | timezone          | America/New_York   |
    Then the response status should be 200
    And the response body's meta.grouping.timezone should be "America/New_York"
    And the event speedwise totals per event type should match the remembered ones

  # Both endpoints report average events per day, so for each vehicle event type the speed
  # buckets add up to the same total as the /events/timewise time buckets.
  Scenario: Speedwise totals match the timewise totals for the same window
    When I request event timewise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the event timewise averages
    And I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    Then the response status should be 200
    And the event speedwise totals per event type should match the remembered event timewise totals

  Scenario Outline: Filtering by event_type <types> reports only those types
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | <types>      |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 6 speed buckets
    And the event speedwise averages should cover the event types "<types>"

    Examples:
      | types   |
      | 0       |
      | 8       |
      | 2,4,9   |

  # Note: the doc only lists full date-time formats, but plain dates are accepted too.
  Scenario: Date-only timestamps are accepted
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{DAY}}      |
      | timestamp[end]    | {{NEXT_DAY}} |
    Then the response status should be 200
    And the response body should contain event speedwise averages for 6 speed buckets

  Scenario: An unknown sid returns no averages
    When I request event speedwise averages with the following query parameters:
      | sid               | site-999     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
    Then the response status should be 200
    And the response body should contain no event speedwise averages

  Scenario Outline: A request without <missing> is rejected
    When I request event speedwise averages with the following query parameters:
      | <key1>  | <value1>  |
      | <key2>  | <value2>  |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | missing           | key1              | value1      | key2              | value2      | error                              |
      | sid               | timestamp[start]  | {{START}}Z  | timestamp[end]    | {{END}}Z    | Missing required filters: sid      |
      | timestamp[start]  | sid               | site-247    | timestamp[end]    | {{END}}Z    | timestamp must have a start value  |
      | timestamp[end]    | sid               | site-247    | timestamp[start]  | {{START}}Z  | timestamp must have an end value   |

  Scenario Outline: Invalid speed_buckets "<thresholds>" are rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | speed_buckets     | <thresholds>   |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | thresholds  | error                                                                                  |
      | 0           | Invalid speed_buckets field. speed_buckets must be an array of at least 2 values       |
      | abc         | Invalid speed_buckets field. speed_buckets must be an array of at least 2 values       |
      | 20,10       | Invalid speed_buckets field. speed_buckets must be an array of ascending Numeric values |
      | 0,10,10     | Invalid speed_buckets field. speed_buckets must be an array of ascending Numeric values |
      | -5,10       | Invalid speed_buckets field. speed_buckets must be an array of positive integers.      |

  Scenario: An unsupported speed_unit is rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | speed_unit        | ms           |
    Then the response status should be 422
    And the response body should contain the error "Invalid grouping option: speed_unit. Allowed: mph, kph. Got: ms"

  Scenario Outline: A VRU event_type <types> is rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | <types>      |
    Then the response status should be 422
    And the response body should contain the error "This report supports vehicle-related event types only. Unsupported event types: <name>"

    Examples:
      | types  | name                          |
      | 5      | Pedestrian Signal Violation   |
      | 6      | Illegal Crossing              |
      | 0,5    | Pedestrian Signal Violation   |

  Scenario Outline: An event_type <types> the site doesn't support is rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | <types>      |
    Then the response status should be 422
    And the response body should contain the error "You have specified unsupported event types for this site: Event Type <types>"

    Examples:
      | types |
      | 1     |
      | 99    |

  Scenario: An invalid timezone is rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | timezone          | Not/AZone    |
    Then the response status should be 422
    And the response body should contain the error "Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC)"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request event speedwise averages without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request event speedwise averages without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: an invalid timestamp isn't validated; the request returns 200 with every average at 0
  # - wrong data instead of an error.
  @events-speedwise-bug
  Scenario Outline: An invalid timestamp[<field>] is rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247   |
      | timestamp[start]  | <start>    |
      | timestamp[end]    | <end>      |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | field  | start        | end          |
      | start  | not-a-date   | {{END}}Z     |
      | end    | {{START}}Z   | not-a-date   |

  # Bug: a non-numeric event_type is read as type 0 and returns event type 0 with every
  # average at 0 - wrong data.
  @events-speedwise-bug
  Scenario: A non-numeric event_type is rejected
    When I request event speedwise averages with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | event_type[]      | abc          |
    Then the response status should be 422
    And the response body should contain an error message
