@api
Feature: Zone occupancies API
  As an API automation engineer
  I want to verify GET /api/v1/reports/occupancies
  So that estimated zone occupancies per movement and time slot are validated

  # Occupancy is a percentage, estimated per zone and clamped to [occupancy_lower,
  # occupancy_upper]. The response is a complete grid: one row per group for each of the day's
  # 1440 / time_interval slots. days_online 0 with a null value means the site was never online
  # at that time of day - distinct from a real 0.0 (online and empty).
  # The default test window (TEST_DATA_START_DATE..TEST_DATA_END_DATE) has 5 online days.
  # zone_id[] and class_type[] take comma-separated values.

  Scenario: Valid request returns a complete grid of hourly occupancies per movement
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "movement" with 24 slots per day
    And the occupancies should have 14 groups
    And every occupancy slot should have 5 days online
    And some occupancies should be above zero
    And every occupancy should equal its occupancy_max
    And the response body's meta.grouping.timezone should be "utc"
    And the occupancy meta.grouping.zone_ids should be "24,25,26,27,50,51,134,135,136,137,138,139,140,141"

  Scenario Outline: group_by <group_by> returns <groups> groups
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | group_by          | <group_by>   |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "<group_by>" with 24 slots per day
    And the occupancies should have <groups> groups

    Examples:
      | group_by      | groups |
      | movement      | 14     |
      | lane          | 11     |
      | approach      | 4      |
      | intersection  | 1      |

  # Per the doc, occupancy is computed per zone and only then combined: a group reports the
  # mean of its zones' occupancies, alongside the busiest single zone (occupancy_max).
  Scenario Outline: group_by <group_by> is the mean of its movements' occupancies
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the occupancies
    And I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | group_by          | <group_by>   |
    Then the response status should be 200
    And the occupancy total_samples should match the remembered one
    And the occupancies should be the means of the remembered movement occupancies

    Examples:
      | group_by      |
      | lane          |
      | approach      |
      | intersection  |

  Scenario Outline: time_interval <minutes> gives <slots> slots per day
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | <minutes>      |
      | group_by          | intersection   |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with <slots> slots per day

    Examples:
      | minutes | slots |
      | 5       | 288   |
      | 15      | 96    |
      | 30      | 48    |
      | 60      | 24    |

  # Per the doc, rolling 5-minute slots into a larger interval averages them (occupancy is a
  # fraction), unlike the counts reports which sum.
  Scenario Outline: <minutes>-minute occupancies average into the hourly occupancies
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | <minutes>      |
      | group_by          | approach       |
    And I remember the occupancies
    And I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | approach       |
    Then the response status should be 200
    And the occupancy total_samples should match the remembered one
    And the occupancies should be the averages of the remembered shorter slots

    Examples:
      | minutes |
      | 5       |
      | 15      |
      | 30      |

  # New York is UTC-4 in October, so the UTC 00:00 slot becomes the 20:00 slot.
  Scenario: timezone shifts the occupancies into local time slots
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | approach       |
    And I remember the occupancies
    And I request occupancies with the following query parameters:
      | sid               | site-247           |
      | timestamp[start]  | {{START}}Z         |
      | timestamp[end]    | {{END}}Z           |
      | time_interval     | 60                 |
      | group_by          | approach           |
      | timezone          | America/New_York   |
    Then the response status should be 200
    And the response body's meta.grouping.timezone should be "America/New_York"
    And the occupancies should equal the remembered ones shifted by -4 hours

  Scenario: zone_id limits the grid to those zones
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the occupancies
    And I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | zone_id[]         | 135,24       |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "movement" with 24 slots per day
    And the occupancies should have 2 groups
    And the occupancy meta.grouping.zone_ids should be "24,135"
    And the occupancy total_samples should be less than the remembered one

  Scenario: class_type limits which road users occupy the zone
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | intersection   |
    And I remember the occupancies
    And I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | intersection   |
      | class_type[]      | bus            |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with 24 slots per day
    And the occupancy total_samples should be less than the remembered one

  # Pedestrians never occupy vehicle zones, but the site was online: every slot is a real 0.0.
  Scenario: Online slots with nobody in the zone are a real zero, not null
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | intersection   |
      | class_type[]      | pedestrian     |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with 24 slots per day
    And every occupancy slot should be a real zero

  # Only the first half of the day is in range, so the rest of the slots were never online.
  Scenario: Slots outside the requested hours have no days online
    When I request occupancies with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T11:59:59Z     |
      | time_interval     | 60                    |
      | group_by          | intersection          |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with 24 slots per day
    And only the occupancy slots 0 to 11 should have days online

  Scenario: A single day in range has one day online
    When I request occupancies with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T23:59:59Z     |
      | time_interval     | 60                    |
      | group_by          | intersection          |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with 24 slots per day
    And every occupancy slot should have 1 days online

  Scenario Outline: <case> returns the complete grid with every slot null
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | <start>        |
      | timestamp[end]    | <end>          |
      | time_interval     | 60             |
      | group_by          | intersection   |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with 24 slots per day
    And every occupancy slot should be null with no days online

    Examples:
      | case                         | start                  | end                    |
      | A start after the end        | {{END}}Z               | {{START}}Z             |
      | A range with no stored data  | 2026-01-01T00:00:00Z   | 2026-01-05T23:59:59Z   |

  # Note: the doc only lists full date-time formats, but plain dates are accepted too.
  Scenario: Date-only timestamps are accepted
    When I request occupancies with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{DAY}}        |
      | timestamp[end]    | {{NEXT_DAY}}   |
      | time_interval     | 60             |
      | group_by          | intersection   |
    Then the response status should be 200
    And the response body should contain a complete occupancy grid grouped by "intersection" with 24 slots per day
    And some occupancies should be above zero

  Scenario Outline: A request without <missing> is rejected
    When I request occupancies with the following query parameters:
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
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | <param>           | <value>      |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    # Zone 14 exists on site-247 but is a pedestrian crossing, not a vehicle counting zone.
    Examples:
      | param      | value      | error                                                                                                                |
      | group_by   | zone       | Invalid grouping option: group_by. Allowed: movement, lane, approach, intersection. Got: zone                        |
      | timezone   | Not/AZone  | Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC) |
      | zone_id[]  | 99999      | Invalid zone_id: 99999. Not vehicle counting zones on this site                                                      |
      | zone_id[]  | 14         | Invalid zone_id: 14. Not vehicle counting zones on this site                                                         |
      | zone_id[]  | abc        | Invalid zone_id: zone ids must be integers                                                                           |

  Scenario Outline: An unsupported time_interval <value> is rejected
    When I request occupancies with the following query parameters:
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
    When I request occupancies with the following query parameters:
      | sid               | site-999     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 422
    And the response body should contain the error "Site not found for sid: site-999"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request occupancies without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request occupancies without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: an invalid timestamp isn't validated; the request returns 200 with every slot null, as
  # if the site had never been online.
  @occupancies-bug
  Scenario Outline: An invalid timestamp[<field>] is rejected
    When I request occupancies with the following query parameters:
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

  # Bug: an unknown class_type isn't validated; the request returns 200 with every slot a real
  # 0.0 - indistinguishable from "online and empty".
  @occupancies-bug
  Scenario: An unknown class_type is rejected
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | class_type[]      | airplane     |
    Then the response status should be 422
    And the response body should contain an error message

  # Bug: a non-numeric time_interval is rejected, but the message reports it as 0.
  @occupancies-bug
  Scenario: A non-numeric time_interval is reported as sent
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | abc          |
    Then the response status should be 422
    And the response body should contain the error "Invalid grouping option: time_interval. Allowed: 5, 15, 30, 60. Got: abc"

  # Bug: a fractional time_interval is truncated (60.5 is treated as 60) instead of rejected.
  @occupancies-bug
  Scenario: A fractional time_interval is rejected
    When I request occupancies with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60.5         |
    Then the response status should be 422
    And the response body should contain an error message
