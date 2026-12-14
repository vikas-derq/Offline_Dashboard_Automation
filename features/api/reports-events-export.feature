@api
Feature: Events CSV export API
  As an API automation engineer
  I want to verify the synchronous events CSV export endpoint
  So that exported event data and its filters are validated

  Scenario: Valid request returns an events CSV download limited by per_page
    When I request an events export with the following query parameters:
      | sid       | site-247 |
      | per_page  | 20        |
    Then the response status should be 200
    And the response should be an events CSV download
    And the events CSV download should have 20 rows
    And every events CSV row should be well-formed for sid "site-247"
    And every events CSV row should have the site name "493 - Jefferson E and Chene"
    And every events CSV row should have labels matching their codes

  Scenario: Larger exports stay well-formed with consistent labels
    When I request an events export with the following query parameters:
      | sid       | site-247 |
      | per_page  | 500       |
    Then the response status should be 200
    And the events CSV download should have 500 rows
    And every events CSV row should be well-formed for sid "site-247"
    And every events CSV row should have labels matching their codes

  Scenario: A request with no filters still returns a CSV download
    When I request an events export with the following query parameters:
      | per_page | 2 |
    Then the response status should be 200
    And the response should be an events CSV download
    And the events CSV download should have 2 rows

  # The Swagger doc says "page_number is always 1": a later page returns the same rows.
  Scenario: page_number is ignored and the first page is always exported
    When I request an events export with the following query parameters:
      | sid       | site-247 |
      | per_page  | 3         |
    And I remember the exported event ids
    And I request an events export with the following query parameters:
      | sid          | site-247 |
      | per_page     | 3         |
      | page_number  | 2         |
    Then the response status should be 200
    And the exported event ids should match the remembered ones

  Scenario: Filtering by a timestamp range returns a CSV download
    When I request an events export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 20           |
    Then the response status should be 200
    And the response should be an events CSV download

  Scenario: Filtering by severity_level exports only matching rows
    When I request an events export with the following query parameters:
      | sid               | site-247 |
      | severity_level[]  | H         |
      | per_page          | 50        |
    Then the response status should be 200
    And every events CSV row should have "severity_level" equal to "H"

  Scenario: Filtering by direction exports only matching rows
    When I request an events export with the following query parameters:
      | sid          | site-247 |
      | direction[]  | N         |
      | per_page     | 50        |
    Then the response status should be 200
    And every events CSV row should have "direction" equal to "N"

  Scenario: Filtering by detection_area exports only matching rows
    When I request an events export with the following query parameters:
      | sid               | site-247 |
      | detection_area[]  | N         |
      | per_page          | 50        |
    Then the response status should be 200
    And every events CSV row should have "detection_area" equal to "N"

  Scenario: Filtering by day of the week exports only matching rows
    When I request an events export with the following query parameters:
      | sid                 | site-247 |
      | days_of_the_week[]  | MON       |
      | per_page            | 50        |
    Then the response status should be 200
    And every events CSV row should have "day_of_the_week" equal to "Monday"

  # Note: the speed filter is applied in m/s but the CSV's "speed (kph)" column is converted
  # to km/h, so a 10-50 filter produces 36-180 in the file.
  Scenario: Filtering by speed exports rows within the range converted to km/h
    When I request an events export with the following query parameters:
      | sid         | site-247 |
      | speed[min]  | 10        |
      | speed[max]  | 50        |
      | per_page    | 50        |
    Then the response status should be 200
    And every events CSV row should have "speed (kph)" between 36 and 180

  Scenario: Filtering by a full event_id exports only that event
    When I request an events export with the following query parameters:
      | sid       | site-247                             |
      | event_id  | site-247_17052_33_1791289464047000   |
    Then the response status should be 200
    And the events CSV download should have 1 rows
    And every events CSV row should have "event_id" equal to "site-247_17052_33_1791289464047000"

  # Note: the Swagger doc says event_id is an exact match, but a fragment from the middle of
  # an event_id also matches - it is actually a substring match.
  Scenario: event_id matches by substring rather than exactly
    When I request an events export with the following query parameters:
      | sid       | site-247  |
      | event_id  | 17052_33   |
    Then the response status should be 200
    And every events CSV row should have "event_id" containing "17052_33"

  Scenario: Filtering by the start of an id exports matching events
    When I request an events export with the following query parameters:
      | sid  | site-247  |
      | id   | 2db54347   |
    Then the response status should be 200
    And every events CSV row should have "id" starting with "2db54347"

  # Note: the Swagger doc calls id a "regex partial match", but only the start of an id
  # matches - a fragment from the middle of an existing id finds nothing.
  Scenario: A fragment from the middle of an id does not match
    When I request an events export with the following query parameters:
      | sid  | site-247   |
      | id   | fa2e-4bff   |
    Then the response status should be 200
    And the events CSV download should be completely empty

  Scenario: Filtering by event_type exports only that event type
    When I request an events export with the following query parameters:
      | sid           | site-247 |
      | event_type[]  | 3         |
      | per_page      | 50        |
    Then the response status should be 200
    And every events CSV row should have "event_type_label" equal to "Wrong Way Driver"

  Scenario: Filtering by movement exports only matching rows
    When I request an events export with the following query parameters:
      | sid          | site-247 |
      | movement[]   | TH        |
      | per_page     | 50        |
    Then the response status should be 200
    And every events CSV row should have "movement" equal to "TH"

  Scenario: Filtering by hour of the day returns a CSV download
    When I request an events export with the following query parameters:
      | sid                 | site-247 |
      | hours_of_the_day[]  | 21        |
      | per_page            | 5         |
    Then the response status should be 200
    And the response should be an events CSV download

  Scenario: Filtering by road user direction and movement returns a CSV download
    When I request an events export with the following query parameters:
      | sid                               | site-247 |
      | road_user_direction[selected][]   | E         |
      | road_user_direction[applies_to]   | any       |
      | road_user_movement[selected][]    | TH        |
      | road_user_movement[applies_to]    | any       |
      | per_page                          | 5         |
    Then the response status should be 200
    And the response should be an events CSV download

  Scenario: Filtering by road user class with applies_to returns a CSV download
    When I request an events export with the following query parameters:
      | sid                            | site-247 |
      | road_user_class[selected][]    | car       |
      | road_user_class[applies_to]    | any       |
      | per_page                       | 5         |
    Then the response status should be 200
    And the response should be an events CSV download

  # Note: an export with no matching events is a 0-byte body - not even a header row.
  Scenario: An unknown sid exports a completely empty file
    When I request an events export with the following query parameters:
      | sid       | site-000 |
      | per_page  | 5         |
    Then the response status should be 200
    And the events CSV download should be completely empty

  Scenario: per_page of 0 exports a completely empty file
    When I request an events export with the following query parameters:
      | sid       | site-247 |
      | per_page  | 0         |
    Then the response status should be 200
    And the events CSV download should be completely empty

  # Note: a non-numeric per_page is not rejected - it silently exports an empty file instead
  # of a 422 or the documented 100,000-row default. Likely a backend bug.
  Scenario: A non-numeric per_page silently exports an empty file
    When I request an events export with the following query parameters:
      | sid       | site-247 |
      | per_page  | abc       |
    Then the response status should be 200
    And the events CSV download should be completely empty

  # Note: the Swagger doc says validation errors are text/csv, but they are returned as JSON.
  Scenario Outline: An invalid <param> value is rejected
    When I request an events export with the following query parameters:
      | sid      | site-247 |
      | <param>  | <value>  |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | param               | value |
      | severity_level[]    | X     |
      | direction[]         | Z     |
      | approach[]          | Z     |
      | movement[]          | XX    |
      | detection_area[]    | Z     |
      | days_of_the_week[]  | FOO   |
      | hours_of_the_day[]  | 24    |

  Scenario Outline: A non-numeric <param> value is rejected
    When I request an events export with the following query parameters:
      | sid      | site-247 |
      | <param>  | abc      |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | param            |
      | speed[min]       |
      | time_in_red[max] |
      | pet[min]         |
      | ttc[max]         |
      | gap_time[min]    |
      | max_speed[max]   |

  Scenario: A road user filter without applies_to is rejected
    When I request an events export with the following query parameters:
      | sid                              | site-247 |
      | road_user_direction[selected][]  | N         |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid applies_to value is rejected
    When I request an events export with the following query parameters:
      | sid                            | site-247 |
      | road_user_class[selected][]    | car       |
      | road_user_class[applies_to]    | bogus     |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request an events export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request an events export without the X-FEClient-Key header
    Then the response status should be 401
