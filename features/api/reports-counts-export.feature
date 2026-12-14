@api
Feature: Counts CSV export API
  As an API automation engineer
  I want to verify the synchronous counts CSV export endpoint
  So that exported count data and its filters are validated

  # Array params (zone_id[], class_type[]) take comma-separated values in the tables below;
  # each value is sent as its own query param.

  Scenario: Valid request returns a counts CSV download limited by per_page
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 20           |
    Then the response status should be 200
    And the response should be a counts CSV download
    And the counts CSV download should have 20 rows
    And every counts CSV row should be well-formed for sid "site-247"
    And every counts CSV row should have a timestamp between "{{START}}Z" and "{{END}}Z"
    And the counts CSV rows should be ordered by newest timestamp first

  Scenario: Larger exports stay well-formed
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 500          |
    Then the response status should be 200
    And the counts CSV download should have 500 rows
    And every counts CSV row should be well-formed for sid "site-247"

  Scenario: sid is optional
    When I request a counts export with the following query parameters:
      | per_page | 3 |
    Then the response status should be 200
    And the response should be a counts CSV download
    And the counts CSV download should have 3 rows

  # The Swagger doc says "page_number is always 1": a later page returns the same rows.
  Scenario: page_number is ignored and the first page is always exported
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 3            |
    And I remember the exported count ids
    And I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 3            |
      | page_number       | 2            |
    Then the response status should be 200
    And the exported count ids should match the remembered ones

  Scenario: Timestamps with a UTC offset are honored
    When I request a counts export with the following query parameters:
      | sid               | site-247                   |
      | timestamp[start]  | {{DAY}}T00:00:00+04:00     |
      | timestamp[end]    | {{DAY}}T01:00:00+04:00     |
      | per_page          | 50                         |
    Then the response status should be 200
    And the response should be a counts CSV download
    And every counts CSV row should have a timestamp between "{{DAY}}T00:00:00+04:00" and "{{DAY}}T01:00:00+04:00"

  # Note: the doc only lists full date-time formats, but a plain date is accepted too.
  Scenario: A date-only timestamp[start] is accepted
    When I request a counts export with the following query parameters:
      | sid               | site-247 |
      | timestamp[start]  | {{DAY}}  |
      | per_page          | 5        |
    Then the response status should be 200
    And the response should be a counts CSV download
    And the counts CSV download should have 5 rows

  Scenario Outline: Filtering by <column> exports only matching rows
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <value>      |
      | per_page          | 50           |
    Then the response status should be 200
    And the response should be a counts CSV download
    And every counts CSV row should have "<column>" equal to "<value>"

    Examples:
      | param         | column        | value              |
      | camera_id     | camera_id     | 2                  |
      | grid_id       | grid_id       | 1                  |
      | class_type[]  | class_type    | articulated_truck  |
      | camera_moved  | camera_moved  | false              |

  Scenario Outline: Filtering by several <param> values exports rows matching any of them
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <values>     |
      | per_page          | 100          |
    Then the response status should be 200
    And the response should be a counts CSV download
    And every counts CSV row should have "<column>" in "<values>"

    Examples:
      | param         | column      | values                     |
      | zone_id[]     | zone_id     | 135,140                    |
      | class_type[]  | class_type  | bus,articulated_truck,car  |

  Scenario Outline: Filtering by a <field> range exports only rows inside it
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <field>[min]      | <min>        |
      | <field>[max]      | <max>        |
      | per_page          | 50           |
    Then the response status should be 200
    And the response should be a counts CSV download
    And every counts CSV row should have "<field>" between <min> and <max>

    Examples:
      | field         | min  | max  |
      | waiting_time  | 5    | 10   |
      | avg_speed     | 10   | 12   |

  # Note: the doc says "regex partial match", but only a prefix of the id matches.
  Scenario: Filtering by an id prefix exports the matching row
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | id                | ff74b428     |
      | per_page          | 5            |
    Then the response status should be 200
    And the counts CSV download should have 1 rows
    And every counts CSV row should have "id" starting with "ff74b428"

  Scenario: A fragment from the middle of an id matches nothing
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | id                | 33e9-4676    |
      | per_page          | 5            |
    Then the response status should be 200
    And the counts CSV download should be completely empty

  # Note: an empty result is a 0-byte file, without even the header row.
  Scenario Outline: <case> returns an empty CSV file
    When I request a counts export with the following query parameters:
      | sid               | <sid>        |
      | timestamp[start]  | <start>      |
      | timestamp[end]    | <end>        |
      | <param>           | <value>      |
    Then the response status should be 200
    And the counts CSV download should be completely empty

    Examples:
      | case                         | sid       | start       | end         | param         | value  |
      | An unknown sid               | site-999  | {{START}}Z  | {{END}}Z    | per_page      | 5      |
      | A start after the end        | site-247  | {{END}}Z    | {{START}}Z  | per_page      | 5      |
      | An unknown zone_id           | site-247  | {{START}}Z  | {{END}}Z    | zone_id[]     | 99999  |
      | A negative avg_speed[max]    | site-247  | {{START}}Z  | {{END}}Z    | avg_speed[max] | -1    |
      | camera_moved true (no data)  | site-247  | {{START}}Z  | {{END}}Z    | camera_moved  | true   |
      | per_page 0                   | site-247  | {{START}}Z  | {{END}}Z    | per_page      | 0      |
      | A non-numeric per_page       | site-247  | {{START}}Z  | {{END}}Z    | per_page      | abc    |

  # Note: the doc says 422 responses are text/csv, but they are JSON.
  Scenario Outline: An invalid <param> is rejected with a validation error
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <value>      |
      | per_page          | 5            |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | param              | value     | error                                                          |
      | camera_moved       | maybe     | camera_moved contains invalid values: maybe. Allowed values: true, false |
      | waiting_time[min]  | abc       | waiting_time min value must be numeric                         |
      | waiting_time[max]  | xyz       | waiting_time max value must be numeric                         |
      | avg_speed[min]     | abc       | avg_speed min value must be numeric                            |

  Scenario: An invalid class_type is rejected with the allowed values listed
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | class_type[]      | airplane     |
    Then the response status should be 422
    And the response body should contain the error "class_type contains invalid values: airplane. Allowed values: vehicle, pedestrian, bicycle, mobility_aid, person_mobility_device, bus, truck, single_unit_truck, car, motorbike, pickup_truck, minibus_van, articulated_truck, person, animal, tram"

  Scenario Outline: A <field> range with min above max is rejected
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <field>[min]      | 10           |
      | <field>[max]      | 5            |
    Then the response status should be 422
    And the response body should contain the error "<field> min value cannot be greater than max value"

    Examples:
      | field         |
      | waiting_time  |
      | avg_speed     |

  # Note: the 422 body exposes the raw PostgreSQL error (PG::InvalidDatetimeFormat).
  Scenario: A timestamp that isn't a date is rejected
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | not-a-date   |
      | per_page          | 5            |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request a counts export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request a counts export without the X-FEClient-Key header
    Then the response status should be 401

  # The scenarios below assert the correct behavior and fail until backend bugs are fixed.
  # Exclude them with --tags "not @counts-export-bug".
  @counts-export-bug
  Scenario: A negative per_page is rejected with a validation error
    # Today: 500 "PG::InvalidRowCountInLimitClause: ERROR: LIMIT must not be negative"
    When I request a counts export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | -1           |
    Then the response status should be 422
    And the response body should contain an error message

  @counts-export-bug
  Scenario: Exporting with the default per_page of 100,000 succeeds
    # Today: 500 "Internal Server Error" after ~15s whenever per_page is left out or set to
    # 100000 over a large range, even with a sid.
    When I request a counts export with the following query parameters:
      | sid  | site-247 |
    Then the response status should be 200
    And the response should be a counts CSV download
