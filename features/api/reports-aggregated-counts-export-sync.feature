@api
Feature: Aggregated counts CSV export API (sync)
  As an API automation engineer
  I want to verify GET /api/v1/reports/aggregated_counts_export
  So that exported aggregated counts and their filters are validated

  # Array params (zone_id[], class_type[]) take comma-separated values in the tables below;
  # each value is sent as its own query param.

  Scenario: Valid request returns an aggregated counts CSV download limited by per_page
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 20           |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download
    And the aggregated counts CSV download should have 20 rows
    And every aggregated counts CSV row should be well-formed for sid "site-247"
    And every aggregated counts CSV time_interval should span 5 minutes
    And the aggregated counts CSV rows should be ordered oldest first

  Scenario: Without per_page a full hour of data is exported and stays well-formed
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T00:59:59Z     |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download
    And every aggregated counts CSV row should be well-formed for sid "site-247"
    And every aggregated counts CSV row should have "date" equal to "{{DAY}}"
    And the aggregated counts CSV rows should be ordered oldest first

  # The doc says page_number is always 1: a later page returns the same rows.
  Scenario: page_number is ignored and the first page is always exported
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 3            |
    And I remember the aggregated counts CSV rows
    And I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 3            |
      | page_number       | 2            |
    Then the response status should be 200
    And the aggregated counts CSV rows should match the remembered ones

  Scenario: sid is optional
    When I request an aggregated counts export with the following query parameters:
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 3            |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download
    And the aggregated counts CSV download should have 3 rows

  Scenario Outline: time_interval <minutes> produces <minutes>-minute buckets
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | time_interval     | <minutes>    |
      | per_page          | 50           |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download
    And every aggregated counts CSV time_interval should span <minutes> minutes

    Examples:
      | minutes |
      | 5       |
      | 15      |
      | 30      |
      | 60      |

  Scenario Outline: Aggregating an hour into <minutes>-minute buckets keeps the totals
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T00:59:59Z     |
    And I remember the aggregated counts CSV rows
    And I request an aggregated counts export with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T00:59:59Z     |
      | time_interval     | <minutes>             |
    Then the response status should be 200
    And every aggregated counts CSV time_interval should span <minutes> minutes
    And the aggregated counts totals per class and movement should match the remembered rows

    Examples:
      | minutes |
      | 15      |
      | 60      |

  # The weekday and New York date labels below assume TEST_DATA_DAY=2026-10-03 (a Saturday);
  # update them if that config value changes.
  Scenario: An hour aggregated into 60 minutes is a single bucket per class and movement
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T00:59:59Z     |
      | time_interval     | 60                    |
    Then the response status should be 200
    And every aggregated counts CSV row should be labelled "{{DAY}}" "Saturday" "00:00-01:00"

  # Labels move into the requested timezone: 00:00 UTC is 20:00 the previous day in New York.
  Scenario: timezone shifts the date, day and interval labels
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{DAY}}T00:00:00Z     |
      | timestamp[end]    | {{DAY}}T00:59:59Z     |
      | time_interval     | 60                    |
      | timezone          | America/New_York      |
    Then the response status should be 200
    And every aggregated counts CSV row should be labelled "2026-10-02" "Friday" "20:00-21:00"

  Scenario: Timestamps with a UTC offset are honored
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247                   |
      | timestamp[start]  | {{DAY}}T04:00:00+04:00     |
      | timestamp[end]    | {{DAY}}T04:59:59+04:00     |
      | time_interval     | 60                         |
    Then the response status should be 200
    And every aggregated counts CSV row should be labelled "{{DAY}}" "Saturday" "00:00-01:00"

  Scenario: A lowercase utc timezone is accepted
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | timezone          | utc          |
      | per_page          | 5            |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download

  Scenario Outline: Filtering by <param> exports only matching rows
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <values>     |
      | per_page          | 50           |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download
    And every aggregated counts CSV row should have "class" in "<classes>"

    Examples:
      | param         | values            | classes           |
      | class_type[]  | pedestrian        | pedestrian        |
      | class_type[]  | vehicle,bicycle   | vehicle,bicycle   |

  Scenario: Filtering by zone_id exports rows for that zone only
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | zone_id[]         | 135          |
      | per_page          | 20           |
    Then the response status should be 200
    And the response should be an aggregated counts CSV download
    And every aggregated counts CSV row should have "movement" equal to "WB-2-TH"

  # Note: an empty result is a 0-byte file, without even the header row.
  Scenario Outline: <case> returns an empty CSV file
    When I request an aggregated counts export with the following query parameters:
      | sid               | <sid>        |
      | timestamp[start]  | <start>      |
      | timestamp[end]    | <end>        |
      | <param>           | <value>      |
    Then the response status should be 200
    And the aggregated counts CSV download should be completely empty

    Examples:
      | case                     | sid       | start       | end         | param      | value  |
      | An unknown sid           | site-999  | {{START}}Z  | {{END}}Z    | per_page   | 5      |
      | A start after the end    | site-247  | {{END}}Z    | {{START}}Z  | per_page   | 5      |
      | An unknown zone_id       | site-247  | {{START}}Z  | {{END}}Z    | zone_id[]  | 99999  |
      | per_page 0               | site-247  | {{START}}Z  | {{END}}Z    | per_page   | 0      |
      | A non-numeric per_page   | site-247  | {{START}}Z  | {{END}}Z    | per_page   | abc    |

  # Note: the doc doesn't mark the timestamps as required, but both are.
  Scenario Outline: A request without <missing> is rejected
    When I request an aggregated counts export with the following query parameters:
      | sid    | site-247  |
      | <key>  | <value>   |
    Then the response status should be 422
    And the response body should contain the error "Missing required filters: timestamp"

    Examples:
      | missing              | key               | value       |
      | any timestamp        | per_page          | 5           |
      | timestamp[end]       | timestamp[start]  | {{START}}Z  |
      | timestamp[start]     | timestamp[end]    | {{END}}Z    |

  # Note: the doc says 422 responses are text/csv, but they are JSON.
  Scenario Outline: An invalid <param> is rejected with a validation error
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <value>      |
      | per_page          | 5            |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | param          | value      | error                                                                                                                |
      | time_interval  | 7          | time_interval must be one of: 5, 15, 30, 60                                                                          |
      | time_interval  | 0          | time_interval must be one of: 5, 15, 30, 60                                                                          |
      | time_interval  | abc        | time_interval must be one of: 5, 15, 30, 60                                                                          |
      | timezone       | Not/AZone  | Invalid timezone: Not/AZone. Please provide a valid IANA timezone identifier (e.g., America/New_York, Europe/London, UTC) |
      | class_type[]   | airplane   | class_type contains invalid values: airplane                                                                         |

  Scenario Outline: A timestamp that isn't an ISO8601 datetime is rejected (<case>)
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247   |
      | timestamp[start]  | <start>    |
      | timestamp[end]    | <end>      |
    Then the response status should be 422
    And the response body should contain the error "timestamp start/end must be valid ISO8601 datetimes"

    Examples:
      | case          | start        | end          |
      | not a date    | not-a-date   | {{END}}Z     |
      | date only     | {{DAY}}      | {{NEXT_DAY}} |

  # Note: the 422 body exposes the raw PostgreSQL error (PG::InvalidRowCountInLimitClause).
  Scenario: A negative per_page is rejected
    When I request an aggregated counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | -1           |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request an aggregated counts export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request an aggregated counts export without the X-FEClient-Key header
    Then the response status should be 401
