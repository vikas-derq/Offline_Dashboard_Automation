@api
Feature: Average speeds by movement API
  As an API automation engineer
  I want to verify GET /api/v1/reports/average_speeds/movementwise
  So that sample-weighted average vehicle speeds per movement and time slot are validated

  # The response is a complete grid: one row per group for each of the day's 1440 / time_interval
  # slots (tIdx). A slot with no observations has aggregation_value null and samples 0.
  # Array params (zone_id[], class_type[]) take comma-separated values.
  # On site-247 there are 14 vehicle zones, giving 14 movements, 11 lanes and 4 approaches.

  Scenario: Valid request returns a complete grid of hourly average speeds per movement
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "movement" with 24 slots per day
    And the average speeds should have 14 groups
    And some average speed slots should have samples
    And the response body's meta.grouping.speed_unit should be "kph"
    And the response body's meta.grouping.timezone should be "utc"
    And the average speed meta.grouping.zone_ids should be "24,25,26,27,50,51,134,135,136,137,138,139,140,141"

  Scenario Outline: group_by <group_by> returns <groups> groups
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | group_by          | <group_by>   |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "<group_by>" with 24 slots per day
    And the average speeds should have <groups> groups

    Examples:
      | group_by      | groups |
      | movement      | 14     |
      | lane          | 11     |
      | approach      | 4      |
      | intersection  | 1      |

  # Per the doc, a coarser group is the sample-weighted mean of the movements it contains:
  # SUM(speed x samples) / SUM(samples), with the samples adding up as well.
  Scenario Outline: group_by <group_by> is the sample-weighted mean of the movements
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | group_by          | <group_by>   |
    Then the response status should be 200
    And the average speed total_samples should match the remembered one
    And the average speeds should be the sample-weighted means of the remembered ones

    Examples:
      | group_by      |
      | lane          |
      | approach      |
      | intersection  |

  Scenario Outline: time_interval <minutes> gives <slots> slots per day
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | <minutes>      |
      | group_by          | intersection   |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "intersection" with <slots> slots per day

    Examples:
      | minutes | slots |
      | 5       | 288   |
      | 15      | 96    |
      | 30      | 48    |
      | 60      | 24    |

  Scenario Outline: <minutes>-minute slots combine into the hourly sample-weighted means
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | <minutes>      |
      | group_by          | approach       |
    And I remember the average speeds
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | approach       |
    Then the response status should be 200
    And the average speed total_samples should match the remembered one
    And the average speeds should be the sample-weighted means of the remembered ones

    Examples:
      | minutes |
      | 5       |
      | 15      |
      | 30      |

  Scenario Outline: speed_unit <unit> returns the kph speeds converted to mph
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | speed_unit        | <unit>       |
    Then the response status should be 200
    And the response body's meta.grouping.speed_unit should be "mph"
    And the average speeds should equal the remembered kph speeds converted to mph

    # Note: speed_unit is case-insensitive.
    Examples:
      | unit |
      | mph  |
      | MPH  |

  # New York is UTC-4 in October, so the UTC 00:00 slot becomes the 20:00 slot.
  Scenario: timezone shifts the speeds into local time slots
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{START}}Z     |
      | timestamp[end]    | {{END}}Z       |
      | time_interval     | 60             |
      | group_by          | approach       |
    And I remember the average speeds
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247           |
      | timestamp[start]  | {{START}}Z         |
      | timestamp[end]    | {{END}}Z           |
      | time_interval     | 60                 |
      | group_by          | approach           |
      | timezone          | America/New_York   |
    Then the response status should be 200
    And the response body's meta.grouping.timezone should be "America/New_York"
    And the average speeds should equal the remembered ones shifted by -4 hours

  Scenario: zone_id limits the grid to those zones
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | zone_id[]         | 135,24       |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "movement" with 24 slots per day
    And the average speeds should have 2 groups
    And the average speed meta.grouping.zone_ids should be "24,135"
    And the average speed total_samples should be less than the remembered one

  Scenario Outline: class_type <classes> limits the samples
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    And I remember the average speeds
    And I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | class_type[]      | <classes>    |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "movement" with 24 slots per day
    And the average speed total_samples should be less than the remembered one

    Examples:
      | classes      |
      | bus          |
      | vehicle,bus  |

  # Pedestrians aren't counted in vehicle zones, so every slot is empty but the grid is complete.
  Scenario: A pedestrian class_type returns an empty grid
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | class_type[]      | pedestrian   |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "movement" with 24 slots per day
    And every average speed slot should have no samples

  Scenario Outline: <case> returns the complete grid with no samples
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | <start>        |
      | timestamp[end]    | <end>          |
      | time_interval     | 60             |
      | group_by          | intersection   |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "intersection" with 24 slots per day
    And every average speed slot should have no samples

    Examples:
      | case                         | start                  | end                    |
      | A start after the end        | {{END}}Z               | {{START}}Z             |
      | A range with no stored data  | 2026-01-01T00:00:00Z   | 2026-01-05T23:59:59Z   |

  # Note: the doc only lists full date-time formats, but plain dates are accepted too.
  Scenario: Date-only timestamps are accepted
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247       |
      | timestamp[start]  | {{DAY}}        |
      | timestamp[end]    | {{NEXT_DAY}}   |
      | time_interval     | 60             |
      | group_by          | intersection   |
    Then the response status should be 200
    And the response body should contain a complete average speed grid grouped by "intersection" with 24 slots per day
    And some average speed slots should have samples

  Scenario Outline: A request without <missing> is rejected
    When I request average speeds by movement with the following query parameters:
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
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | <param>           | <value>      |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | param       | value      | error                                                                                                                |
      | group_by    | zone       | Invalid grouping option: group_by. Allowed: movement, lane, approach, intersection. Got: zone                        |
      | speed_unit  | ms         | Invalid grouping option: speed_unit. Allowed: mph, kph. Got: ms                                                      |
      | timezone    | Not/AZone  | Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC) |
      | zone_id[]   | 99999      | Invalid zone_id: 99999. Not vehicle counting zones on this site                                                      |
      | zone_id[]   | abc        | Invalid zone_id: zone ids must be integers                                                                           |

  # Zone 14 exists on site-247 but is a pedestrian crossing, not a vehicle counting zone.
  Scenario: A zone that isn't a vehicle counting zone is rejected
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
      | zone_id[]         | 14           |
    Then the response status should be 422
    And the response body should contain the error "Invalid zone_id: 14. Not vehicle counting zones on this site"

  Scenario Outline: An unsupported time_interval <value> is rejected
    When I request average speeds by movement with the following query parameters:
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

  # Note: unlike the events reports, an unknown sid is an error here, not an empty result.
  Scenario: An unknown sid is rejected
    When I request average speeds by movement with the following query parameters:
      | sid               | site-999     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60           |
    Then the response status should be 422
    And the response body should contain the error "Site not found for sid: site-999"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request average speeds by movement without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request average speeds by movement without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: an invalid timestamp isn't validated; the request returns 200 with every slot empty.
  @average-speeds-bug
  Scenario Outline: An invalid timestamp[<field>] is rejected
    When I request average speeds by movement with the following query parameters:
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

  # Bug: an unknown class_type isn't validated (other reports reject it); the request returns
  # 200 with every slot empty.
  @average-speeds-bug
  Scenario: An unknown class_type is rejected
    When I request average speeds by movement with the following query parameters:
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
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | abc          |
    Then the response status should be 422
    And the response body should contain the error "Invalid grouping option: time_interval. Allowed: 5, 15, 30, 60. Got: abc"

  # Bug: a fractional time_interval is truncated (60.5 is treated as 60) instead of rejected.
  @average-speeds-bug
  Scenario: A fractional time_interval is rejected
    When I request average speeds by movement with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | 60.5         |
    Then the response status should be 422
    And the response body should contain an error message
